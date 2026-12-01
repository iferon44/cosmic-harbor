#!/usr/bin/env bash
# Всё, что добавляется в образ поверх Fedora COSMIC Atomic.
# Чтобы добавить пакет — допишите его в PACKAGES и сделайте git push.
set -euxo pipefail

FEDORA="$(rpm -E %fedora)"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- RPM Fusion (free + nonfree) -------------------------------------------
dnf -y install \
  "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA}.noarch.rpm" \
  "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA}.noarch.rpm"

# --- Copr: Faugus Launcher ---------------------------------------------------
# Репозиторий подключается только на время сборки и удаляется в конце,
# чтобы готовая система не ходила в Copr сама.
COPR_REPOS=(
  faugus/faugus-launcher
)
for c in "${COPR_REPOS[@]}"; do
  curl -fsSL -o "/etc/yum.repos.d/_copr_${c//\//-}.repo" \
    "https://copr.fedorainfracloud.org/coprs/${c}/repo/fedora-${FEDORA}/${c//\//-}-fedora-${FEDORA}.repo"
done

# --- Кодеки: полный ffmpeg и аппаратное видео для AMD (H.264/HEVC) ----------
dnf -y swap ffmpeg-free ffmpeg --allowerasing
dnf -y swap mesa-va-drivers mesa-va-drivers-freeworld --allowerasing

# --- Пакеты ----------------------------------------------------------------
PACKAGES=(
  steam
  steam-devices          # udev-правила для геймпадов и VR (как в Bazzite)
  faugus-launcher        # запуск игр не из Steam через UMU/Proton
  gamescope              # микрокомпозитор Valve: FSR, ограничение FPS, HDR
  gamemode               # профиль производительности на время игры
  mangohud               # оверлей FPS/температур
  vkBasalt               # постобработка Vulkan (резкость, CAS)
  just                   # для ujust
  mokutil                # запись ключа Secure Boot
)
dnf -y install "${PACKAGES[@]}"

# 32-битные версии для старых игр в Steam/Proton
dnf -y install \
  mesa-va-drivers-freeworld.i686 \
  mangohud.i686 \
  gamemode.i686 \
  vkBasalt.i686

# --- Claude и Antigravity (приложения + CLI) ---------------------------------
bash "$HERE/apps.sh"

# --- Твики из Bazzite (файлы в build_files/system/) ----------------------------
cp -a "$HERE/system/." /
# проверка синтаксиса команд ujust
just --justfile /usr/share/cosmic-harbor/justfile --list >/dev/null

# --- Ядро: cachyos (по умолчанию) или fedora — задаётся KERNEL в Containerfile ----
if [[ "${KERNEL:-cachyos}" == cachyos ]]; then
  cp -a "$HERE/kernel-cachyos/." /
  bash "$HERE/kernel.sh"
fi

# --- Уборка ------------------------------------------------------------------
rm -f /etc/yum.repos.d/_copr_*.repo
dnf clean all
