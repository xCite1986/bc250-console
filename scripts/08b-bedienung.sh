#!/usr/bin/env bash
# Phase 8b – Einstellungen im Menü, Controller (Bluetooth), Samba, Eingangsordner,
# USB-Import, Webpanel.
source "$(dirname "$0")/lib.sh"
need_root
check_placeholders SMB_PASSWORD WEBPANEL_TOKEN
U=$CONSOLE_USER; H=/home/$U

log "Pakete"
pacman -S --noconfirm --needed bluez bluez-utils samba wsdd xterm ttf-dejavu xorg-xprop mangohud \
  inotify-tools exfatprogs ntfs-3g dosfstools dkms python
# Xbox-Controller per Bluetooth (DKMS gegen linux-bc250-headers)
sudo -u "$U" paru -S --noconfirm --needed xpadneo-dkms \
  || warn "xpadneo-dkms fehlgeschlagen – Xbox-BT-Controller ggf. eingeschränkt"

install -d /etc/bc250
cp "$ROOT_DIR/config/bc250.conf" /etc/bc250/bc250.conf
[[ -f /etc/bc250/oc-mode ]] || echo "$OC_MODE_DEFAULT" > /etc/bc250/oc-mode
for f in bc250-admin bc250-bt-pair bc250-rescan bc250-inbox bc250-usb-import bc250-menu-run bc250-sysinfo \
         bc250-cu-set bc250-cu-guard bc250-hud bc250-fps-limit bc250-gen-tools; do
  install -m755 "$ROOT_DIR/files/$f" /usr/local/bin/$f
done
install -m755 "$ROOT_DIR/files/webpanel/bc250-webpanel.py" /usr/local/bin/bc250-webpanel

# Statusdatei für alle Werkzeuge (Webpanel, Menü)
cat > /etc/tmpfiles.d/bc250.conf <<EOF
d /run/bc250 0775 root $U -
f /run/bc250/status 0664 root $U -
EOF
systemd-tmpfiles --create /etc/tmpfiles.d/bc250.conf

cat > /etc/sudoers.d/51-bc250-admin <<EOF
$U ALL=(root) NOPASSWD: /usr/local/bin/bc250-admin
EOF
chmod 440 /etc/sudoers.d/51-bc250-admin; visudo -cf /etc/sudoers.d/51-bc250-admin

sudo -u "$U" mkdir -p "$GAMES_ROOT"/{ps5,ps4,switch,switch2,xbox,xbox360,ps3,ps2} \
  "$INBOX_DIR" "$BIOS_DIR"/{switch,ps3,ps2,xbox,ps4}

# --- Bluetooth -------------------------------------------------------
log "Bluetooth"
sed -i 's/^#\?AutoEnable=.*/AutoEnable=true/; s/^#\?FastConnectable.*/FastConnectable = true/' /etc/bluetooth/main.conf
grep -q '^\[Policy\]' /etc/bluetooth/main.conf || printf '\n[Policy]\nAutoEnable=true\n' >> /etc/bluetooth/main.conf
systemctl enable --now bluetooth
lsusb | grep -qi bluetooth || warn "Kein USB-Bluetooth-Adapter erkannt – BC-250 hat kein Onboard-BT"

# --- ES-DE: Systeme 'ps5' + 'Einstellungen', ROM-Verzeichnis ----------
log "ES-DE-Konfiguration"
TOOLS=$H/.local/share/bc250/system-tools
sudo -u "$U" mkdir -p "$TOOLS" "$H/ES-DE/custom_systems" "$H/ES-DE/settings"
install -D -m644 "$ROOT_DIR/files/system-tools/entries.tsv" /etc/bc250/entries.tsv
sudo -u "$U" /usr/local/bin/bc250-gen-tools /etc/bc250/entries.tsv "$TOOLS" \
  "$H/ES-DE/gamelists/einstellungen/gamelist.xml"
# Standardwerte Leistungsanzeige / Bildrate
sudo -u "$U" /usr/local/bin/bc250-hud "$HUD_DEFAULT" >/dev/null
sudo -u "$U" mkdir -p "$H/.config/bc250"; echo "$FPS_LIMIT_DEFAULT" | sudo -u "$U" tee "$H/.config/bc250/fps-limit" >/dev/null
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
  <system>
    <name>einstellungen</name>
    <fullname>Einstellungen</fullname>
    <path>$TOOLS</path>
    <extension>.sh</extension>
    <command>/usr/local/bin/bc250-menu-run %ROM%</command>
    <platform>pc</platform>
    <theme>ports</theme>
  </system>
</systemList>
EOF
SET=$H/ES-DE/settings/es_settings.xml
if [[ ! -f $SET ]]; then
  sudo -u "$U" tee "$SET" >/dev/null <<EOF
<?xml version="1.0"?>
<string name="ROMDirectory" value="$GAMES_ROOT" />
<bool name="ShowQuitMenu" value="true" />
EOF
else
  warn "es_settings.xml existiert – ROMDirectory=$GAMES_ROOT manuell prüfen"
fi

# --- Samba -----------------------------------------------------------
log "Samba-Freigaben spiele / eingang / bios"
[[ -f /etc/samba/smb.conf.orig ]] || cp /etc/samba/smb.conf /etc/samba/smb.conf.orig 2>/dev/null || true
cat > /etc/samba/smb.conf <<EOF
[global]
   workgroup = WORKGROUP
   server string = BC-250 Konsole
   netbios name = ${HOSTNAME^^}
   server min protocol = SMB2_10
   map to guest = never
   load printers = no
   disable spoolss = yes
   socket options = TCP_NODELAY IPTOS_LOWDELAY
   use sendfile = yes
   aio read size = 1
   aio write size = 1

[spiele]
   path = $GAMES_ROOT
   valid users = $U
   writable = yes
   force user = $U
   create mask = 0644
   directory mask = 0755

[eingang]
   path = $INBOX_DIR
   valid users = $U
   writable = yes
   force user = $U

[bios]
   path = $BIOS_DIR
   valid users = $U
   writable = yes
   force user = $U
EOF
testparm -s >/dev/null
printf '%s\n%s\n' "$SMB_PASSWORD" "$SMB_PASSWORD" | smbpasswd -s -a "$U"
systemctl enable --now smb wsdd

# --- Eingangsordner (Path-Unit) --------------------------------------
cat > /etc/systemd/system/bc250-inbox.path <<EOF
[Unit]
Description=BC250: Eingangsordner überwachen
[Path]
PathChanged=$INBOX_DIR
MakeDirectory=yes
[Install]
WantedBy=multi-user.target
EOF
cat > /etc/systemd/system/bc250-inbox.service <<'EOF'
[Unit]
Description=BC250: Eingangsordner verarbeiten
[Service]
Type=oneshot
ExecStart=/usr/local/bin/bc250-inbox
Nice=10
IOSchedulingClass=idle
EOF

# --- USB-Import ------------------------------------------------------
cat > /etc/udev/rules.d/90-bc250-usb.rules <<'EOF'
ACTION=="add", SUBSYSTEM=="block", ENV{ID_BUS}=="usb", ENV{ID_FS_USAGE}=="filesystem", \
  TAG+="systemd", ENV{SYSTEMD_WANTS}+="bc250-usb-import@%k.service"
EOF
cat > /etc/systemd/system/bc250-usb-import@.service <<'EOF'
[Unit]
Description=BC250: USB-Import von %I
[Service]
Type=oneshot
ExecStart=/usr/local/bin/bc250-usb-import %I
Nice=10
EOF
udevadm control --reload

# --- Webpanel --------------------------------------------------------
cat > /etc/systemd/system/bc250-webpanel.service <<EOF
[Unit]
Description=BC250 Webpanel
After=network-online.target
[Service]
User=$U
ExecStart=/usr/bin/python3 /usr/local/bin/bc250-webpanel
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now bc250-inbox.path bc250-webpanel.service

ok "Webpanel: http://${STATIC_IP%/*}:$WEBPANEL_PORT/?t=<TOKEN>  (einmal mit Token öffnen)"
ok "Freigaben: \\\\${HOSTNAME}\\spiele  \\\\${HOSTNAME}\\eingang  \\\\${HOSTNAME}\\bios"
phase_done 8b
