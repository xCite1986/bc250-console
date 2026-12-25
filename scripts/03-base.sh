#!/usr/bin/env bash
# Phase 3 – Pakete, AUR-Helper, Build-Toolchain, Audio, gamescope.
source "$(dirname "$0")/lib.sh"
need_root

log "Systemupdate + Pakete"
pacman -Syu --noconfirm --needed \
  clang cmake ninja glslang sdl3 python python-pip jq curl wget unzip zstd \
  gamescope xorg-xwayland mangohud gamemode \
  pipewire pipewire-pulse pipewire-alsa wireplumber \
  lib32-mesa lib32-vulkan-radeon \
  bc kmod cpio pahole mkinitcpio systemd-ukify

log "AUR-Helper paru (als $CONSOLE_USER)"
if ! command -v paru >/dev/null; then
  sudo -u "$CONSOLE_USER" bash -c '
    set -e; cd /tmp; rm -rf paru-bin
    git clone https://aur.archlinux.org/paru-bin.git
    cd paru-bin && makepkg -si --noconfirm'
fi

log "Sensoren"
sensors-detect --auto >/dev/null 2>&1 || true

# Mesa-Version prüfen (BC-250 braucht >= 25.1.3)
MESA=$(pacman -Q mesa | awk '{print $2}')
log "Mesa: $MESA"

phase_done 3
