#!/usr/bin/env bash
# Всё, что добавляется в образ поверх Fedora COSMIC Atomic.
# Чтобы добавить пакет — допишите его в PACKAGES и сделайте git push.
set -euxo pipefail

FEDORA="$(rpm -E %fedora)"

# --- RPM Fusion (free + nonfree) -------------------------------------------
dnf -y install \
  "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA}.noarch.rpm" \
  "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA}.noarch.rpm"

# --- Кодеки: полный ffmpeg и аппаратное видео для AMD (H.264/HEVC) ----------
dnf -y swap ffmpeg-free ffmpeg --allowerasing
dnf -y swap mesa-va-drivers mesa-va-drivers-freeworld --allowerasing

# --- Пакеты ----------------------------------------------------------------
PACKAGES=(
  steam
)
dnf -y install "${PACKAGES[@]}"

# 32-битный драйвер видео для Steam/Proton с теми же кодеками
dnf -y install mesa-va-drivers-freeworld.i686

dnf clean all
