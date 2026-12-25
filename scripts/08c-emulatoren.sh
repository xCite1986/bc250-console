#!/usr/bin/env bash
# Phase 8c – Weitere Emulatoren als AppImages in ~/Applications.
# ES-DE findet AppImages dort über seine eingebauten Find-Rules.
# TODO(Claude Code): Asset-Muster gegen die aktuellen Releases prüfen und
#   Find-Rules von ES-DE (es_find_rules.xml) mit den Dateinamen abgleichen.
#   Falls nötig ~/ES-DE/custom_systems/es_find_rules.xml ergänzen.
source "$(dirname "$0")/lib.sh"
need_root
U=$CONSOLE_USER; APPS=/home/$U/Applications
sudo -u "$U" mkdir -p "$APPS"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pacman -S --noconfirm --needed fuse2 unzip p7zip

# gh_appimage <repo> <asset-regex> <zieldatei>
gh_appimage() {
  local repo=$1 rx=$2 dest=$3 url
  url=$(curl -fsSL "https://api.github.com/repos/$repo/releases?per_page=5" \
        | jq -r --arg rx "$rx" '[.[].assets[] | select(.name|test($rx))][0].browser_download_url')
  [[ -n $url && $url != null ]] || { warn "$repo: kein Asset für /$rx/"; return 1; }
  log "$repo ← $(basename "$url")"
  curl -fL "$url" -o "$TMP/dl"
  case $url in
    *.zip)              unzip -oq "$TMP/dl" -d "$TMP/x" ;;
    *.tar.gz|*.tgz)     mkdir -p "$TMP/x"; tar -xzf "$TMP/dl" -C "$TMP/x" ;;
    *.7z)               7z x -y -o"$TMP/x" "$TMP/dl" >/dev/null ;;
    *)                  mkdir -p "$TMP/x"; mv "$TMP/dl" "$TMP/x/$(basename "$url")" ;;
  esac
  local f; f=$(find "$TMP/x" -iname '*.AppImage' | head -1)
  if [[ -n $f ]]; then install -m755 -o "$U" "$f" "$APPS/$dest"
  else warn "$repo: kein AppImage im Archiv – Inhalt nach $APPS/${dest%.AppImage}/"
       sudo -u "$U" mkdir -p "$APPS/${dest%.AppImage}"; cp -a "$TMP/x"/. "$APPS/${dest%.AppImage}/"
       chown -R "$U": "$APPS/${dest%.AppImage}"
  fi
  rm -rf "$TMP/x" "$TMP/dl"
}

[[ $EMU_PS4_SHADPS4 == 1 ]]   && gh_appimage shadps4-emu/shadPS4 '(?i)linux.*(qt|sdl).*\.(zip|AppImage)$' shadPS4.AppImage
[[ $EMU_XBOX_XEMU == 1 ]]     && gh_appimage xemu-project/xemu '(?i)x86_64\.AppImage$' xemu.AppImage
[[ $EMU_XBOX360_XENIA == 1 ]] && gh_appimage xenia-canary/xenia-canary-releases '(?i)linux' xenia_canary.AppImage
[[ $EMU_PS3_RPCS3 == 1 ]]     && gh_appimage RPCS3/rpcs3-binaries-linux '(?i)x86_64.*\.AppImage$' rpcs3.AppImage
[[ $EMU_PS2_PCSX2 == 1 ]]     && gh_appimage PCSX2/pcsx2 '(?i)linux.*appimage.*\.AppImage$' pcsx2-Qt.AppImage

if [[ $EMU_SWITCH_EDEN == 1 ]]; then
  # Eden wird nicht über GitHub verteilt (eigener Forgejo-Server).
  warn "TODO(Claude Code): Eden-Linux-AppImage von der offiziellen Eden-Seite holen"
  warn "  → $APPS/eden.AppImage. Keine Snap-Pakete, keine Drittanbieter-Mirrors."
fi
if [[ $EMU_SWITCH2_EGLANTINE == 1 ]]; then
  warn "TODO(Claude Code): Eglantine (Switch 2, experimentell) – offizielles Repo prüfen,"
  warn "  als eigenes ES-DE-System 'switch2' mit eigener Find-Rule eintragen."
fi

ls -la "$APPS"
cat <<EOF

Benötigte Dateien aus EIGENEN Geräten (Freigabe \\\\$HOSTNAME\\bios):
  switch/  prod.keys, title.keys, Firmware   (vom eigenen Switch gedumpt)
  ps3/     PS3UPDAT.PUP                       (offizielles Sony-Firmware-Update)
  ps2/     BIOS                               (von eigener PS2 gedumpt)
  xbox/    MCPX-Boot-ROM, BIOS, HDD-Image     (von eigener Xbox)
  ps4/     sys_modules (nur einzelne Spiele)  (von eigener PS4)
Die Emulatoren erwarten diese Dateien an eigenen Orten – Ersteinrichtung je Emulator
einmalig per Maus/Tastatur (siehe docs/EMULATOREN.md).
EOF
phase_done 8c
