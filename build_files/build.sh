#!/usr/bin/env bash
# Всё, что добавляется в образ поверх Fedora Kinoite (KDE Plasma).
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
  kitty                  # терминал по умолчанию
  unrar                  # распаковка .rar (RPM Fusion nonfree)
  glances                # монитор системы в терминале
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

# --- Kitty — терминал по умолчанию в KDE ("Открыть в терминале" и т. п.) ---------
# Konsole остаётся установленным, его сочетание клавиш Ctrl+Alt+T не меняется.
test -f /usr/share/applications/kitty.desktop
KDEG=/usr/share/kde-settings/kde-profile/default/xdg/kdeglobals
if [ -f "$KDEG" ] && grep -q '^\[General\]' "$KDEG"; then
  sed -i '/^\[General\]/a TerminalApplication=kitty\nTerminalService=kitty.desktop' "$KDEG"
  grep -q '^TerminalApplication=kitty' "$KDEG"
  echo "terminal -> kitty"
else
  echo "ВНИМАНИЕ: не удалось назначить kitty терминалом по умолчанию ($KDEG)"
fi

# --- Flathub (подключается при первой загрузке) ------------------------------
curl -fsSL -o /usr/share/cosmic-harbor/flathub.flatpakrepo https://dl.flathub.org/repo/flathub.flatpakrepo
grep -qx 'Url=https://dl.flathub.org/repo/' /usr/share/cosmic-harbor/flathub.flatpakrepo
grep -q '^GPGKey=' /usr/share/cosmic-harbor/flathub.flatpakrepo
ls -l /usr/share/flatpak/remotes.d /etc/flatpak/remotes.d 2>/dev/null || true
systemctl enable harbor-flathub.service

# --- Экран входа после перехода с COSMIC и т. п. ----------------------------------
# Ссылка /etc/.../display-manager.service от прежнего рабочего стола может остаться битой;
# при каждой загрузке юнит проверяет её и при необходимости переключает на plasmalogin.
test -x /usr/libexec/harbor-fix-display-manager
systemctl enable harbor-fix-display-manager.service
test -L /etc/systemd/system/graphical.target.wants/harbor-fix-display-manager.service

# --- Автообновления ----------------------------------------------------------
# Система: rpm-ostree каждый день скачивает новый образ и готовит его к следующей
# перезагрузке — сам компьютер не перезагружается.
CONF=/etc/rpm-ostreed.conf
if grep -qE '^#?\s*AutomaticUpdatePolicy=' "$CONF"; then
  sed -i -E 's/^#?\s*AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/' "$CONF"
elif grep -q '^\[Daemon\]' "$CONF"; then
  sed -i '/^\[Daemon\]/a AutomaticUpdatePolicy=stage' "$CONF"
else
  printf '[Daemon]\nAutomaticUpdatePolicy=stage\n' >> "$CONF"
fi
grep -qx 'AutomaticUpdatePolicy=stage' "$CONF"
cat "$CONF"
systemctl enable rpm-ostreed-automatic.timer
# bootc-таймер сам перезагружает компьютер — такого не нужно
systemctl is-enabled bootc-fetch-apply-updates.timer 2>/dev/null && systemctl disable bootc-fetch-apply-updates.timer || true
# Flatpak-приложения: общие и пользовательские, раз в день
systemctl enable harbor-flatpak-update.timer
systemctl --global enable harbor-flatpak-user-update.timer

# --- Ядро: cachyos (по умолчанию) или fedora — задаётся KERNEL в Containerfile ----
if [[ "${KERNEL:-cachyos}" == cachyos ]]; then
  cp -a "$HERE/kernel-cachyos/." /
  bash "$HERE/kernel.sh"
fi

# --- Уборка ------------------------------------------------------------------
rm -f /etc/yum.repos.d/_copr_*.repo
dnf clean all
