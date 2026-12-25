#!/usr/bin/env bash
# Phase 8 – Autologin → gamescope → ES-DE (Spielauswahl) → kyty-run.
source "$(dirname "$0")/lib.sh"
need_root
U=$CONSOLE_USER; H=/home/$U

log "ES-DE installieren"
sudo -u "$U" paru -S --noconfirm --needed emulationstation-de \
  || sudo -u "$U" paru -S --noconfirm --needed es-de-appimage \
  || die "ES-DE nicht installierbar – AUR-Namen prüfen"
ESDE_BIN=$(command -v es-de || command -v emulationstation || echo /opt/es-de/ES-DE.AppImage)

log "ES-DE: eigenes System 'ps5' (Spiele = Ordner mit Endung .ps5)"
sudo -u "$U" mkdir -p "$H/ES-DE/custom_systems" "$GAMES_DIR"
sudo -u "$U" tee "$H/ES-DE/custom_systems/es_systems.xml" >/dev/null <<EOF
<?xml version="1.0"?>
<systemList>
  <system>
    <name>ps5</name>
    <fullname>Sony PlayStation 5</fullname>
    <path>$GAMES_DIR</path>
    <extension>.ps5 .PS5</extension>
    <command label="KytyPS5 Native">/usr/local/bin/kyty-run %ROM%</command>
    <platform>ps5</platform>
    <theme>ps5</theme>
  </system>
</systemList>
EOF

log "Autologin auf tty1"
install -d /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\\\u' --noclear --skip-login --nonewline --noissue --autologin $U %I \$TERM
EOF

log "Session-Start: gamescope + ES-DE, Neustart bei Absturz"
sudo -u "$U" tee "$H/.bash_profile" >/dev/null <<EOF
[[ -f ~/.bashrc ]] && . ~/.bashrc
if [[ -z \$SSH_CONNECTION && \$(tty) == /dev/tty1 ]]; then
  export ENABLE_GAMESCOPE_WSI=1
  while true; do
    export MANGOHUD_CONFIGFILE=\$HOME/.config/MangoHud/MangoHud.conf
    gamescope -f -e --adaptive-sync --mangoapp -W 1920 -H 1080 -- \\
      bash -c '/usr/local/bin/bc250-fps-limit --apply-only >/dev/null 2>&1; exec $ESDE_BIN --no-splash' \\
      >~/.local/state/session.log 2>&1
    sleep 2
  done
fi
EOF
sudo -u "$U" mkdir -p "$H/.local/state"

# Konsole: keine Kernel-Meldungen auf tty1
echo 'kernel.printk = 3 3 3 3' > /etc/sysctl.d/20-quiet-printk.conf

# Ungenutzte Dienste, die Boot verzögern
systemctl disable --now systemd-networkd-wait-online.service 2>/dev/null || true
systemctl mask systemd-networkd-wait-online.service

phase_done 8
log "systemd-analyze nach dem nächsten Boot prüfen: systemd-analyze blame | head -20"
