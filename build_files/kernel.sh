#!/usr/bin/env bash
# Замена ядра Fedora на kernel-cachyos (BORE, NTSync, HDR-патчи для AMD, sched-ext).
# Официальный порт CachyOS для Fedora: Copr bieszczaders/kernel-cachyos.
# Требует CPU с x86-64-v3 и выключенный Secure Boot (ядро не подписано).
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
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "$KVER" --reproducible --zstd --add ostree -f "/usr/lib/modules/$KVER/initramfs.img"
chmod 0600 "/usr/lib/modules/$KVER/initramfs.img"
test -f "/usr/lib/modules/$KVER/vmlinuz"

# 4. SELinux: ядру CachyOS нужен domain_kernel_load_modules (см. описание Copr).
#    В контейнере setsebool не работает — включаем один раз при загрузке.
systemctl enable harbor-cachyos-selinux.service

echo "kernel-cachyos $KVER"
