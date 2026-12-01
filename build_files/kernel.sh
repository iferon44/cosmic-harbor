#!/usr/bin/env bash
# Замена ядра Fedora на kernel-cachyos (BORE, NTSync, HDR-патчи для AMD, sched-ext).
# Официальный порт CachyOS для Fedora: Copr bieszczaders/kernel-cachyos.
# Требует CPU с x86-64-v3. Для Secure Boot ядро подписывается ключом cosmic-harbor
# (шаг 4; ключ передаётся секретом sbkey), его нужно один раз записать в MOK.
#
# Вызывается из build.sh, только если KERNEL=cachyos.
set -euxo pipefail

FEDORA="$(rpm -E %fedora)"
REPO=/etc/yum.repos.d/_copr_kernel-cachyos.repo

curl -fsSL -o "$REPO" \
  "https://copr.fedorainfracloud.org/coprs/bieszczaders/kernel-cachyos/repo/fedora-${FEDORA}/bieszczaders-kernel-cachyos-fedora-${FEDORA}.repo"

# 1. Убрать ядро Fedora (в контейнере оно не запущено, удаляем напрямую)
OLD_KVERS="$(ls /usr/lib/modules)"
rpm -e --nodeps $(rpm -qa 'kernel' 'kernel-core' 'kernel-modules' 'kernel-modules-core' 'kernel-modules-extra' 'kernel-uki-virt')
# initramfs.img и прочее, чего нет в RPM, остаётся — чистим, иначе в образе окажется два ядра
for k in $OLD_KVERS; do rm -rf "/usr/lib/modules/$k"; done

# 2. Поставить kernel-cachyos
dnf -y install kernel-cachyos
rm -f "$REPO"

# 3. initramfs для bootc/ostree
KVER="$(ls /usr/lib/modules)"
[[ "$(wc -w <<<"$KVER")" == 1 ]] || { echo "Ожидалось одно ядро, найдено: $KVER"; exit 1; }
INITRD="/usr/lib/modules/$KVER/initramfs.img"
# /root в образе — ссылка на /var/roothome; без этой папки dracut-install падает
mkdir -p /var/roothome
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "$KVER" --reproducible --zstd --add ostree -f "$INITRD"
chmod 0600 "$INITRD"
test -f "/usr/lib/modules/$KVER/vmlinuz"
# dracut не всегда возвращает ошибку — проверяем, что initramfs полноценный
lsinitrd "$INITRD" > /tmp/initrd-list.txt
grep -q 'ostree-prepare-root' /tmp/initrd-list.txt || { echo "initramfs без ostree — сборка сломана"; exit 1; }
grep -c '\.ko' /tmp/initrd-list.txt
rm -f /tmp/initrd-list.txt
rmdir /var/roothome 2>/dev/null || true

# 4. Подпись ядра своим ключом Secure Boot (MOK).
#    Модули уже подписаны ключом сборки CachyOS и встроены в ядро — их не трогаем.
#    Приватный ключ приходит из секрета сборки (/run/secrets/sbkey), в образ не попадает.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CERT_DER="$HERE/system/usr/share/cosmic-harbor/secure-boot.der"
if [[ -s /run/secrets/sbkey ]]; then
  SB="$(mktemp -d)"
  dnf -y install sbsigntools openssl
  openssl x509 -inform DER -in "$CERT_DER" -out "$SB/cert.pem"
  sbsign --key /run/secrets/sbkey --cert "$SB/cert.pem" \
         --output "$SB/vmlinuz" "/usr/lib/modules/$KVER/vmlinuz"
  install -m 0755 "$SB/vmlinuz" "/usr/lib/modules/$KVER/vmlinuz"
  sbverify --cert "$SB/cert.pem" "/usr/lib/modules/$KVER/vmlinuz"
  dnf -y remove sbsigntools
  rm -rf "$SB"
  echo "Ядро подписано ключом Secure Boot cosmic-harbor"
else
  echo "ВНИМАНИЕ: секрета sbkey нет — ядро НЕ подписано, с Secure Boot не загрузится"
fi

# 5. SELinux: ядру CachyOS нужен domain_kernel_load_modules (см. описание Copr).
#    В контейнере setsebool не работает — включаем один раз при загрузке.
systemctl enable harbor-cachyos-selinux.service

echo "kernel-cachyos $KVER"
