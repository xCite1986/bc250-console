#!/usr/bin/env bash
# Phase 2 – Statische IP mit DHCP-Rückfall (systemd-networkd).
# Logik: Boot startet immer statisch. Ist das Gateway nach FALLBACK_WAIT_S
# nicht erreichbar, schaltet bc250-net-fallback.service auf DHCP um.
# Beim nächsten Boot wird wieder statisch versucht.
source "$(dirname "$0")/lib.sh"
need_root
check_placeholders STATIC_IP STATIC_GW STATIC_DNS
IFACE=$(detect_iface)
log "Interface: $IFACE"

install -d /etc/bc250/network
cat > /etc/bc250/network/static.network <<EOF
[Match]
Name=$IFACE

[Network]
Address=$STATIC_IP
Gateway=$STATIC_GW
DNS=$STATIC_DNS
IPv6AcceptRA=yes
EOF

cat > /etc/bc250/network/dhcp.network <<EOF
[Match]
Name=$IFACE

[Network]
DHCP=yes
EOF

cat > /usr/local/bin/bc250-net-select <<EOF
#!/usr/bin/env bash
# \$1 = static | dhcp
set -e
ln -sf /etc/bc250/network/\$1.network /etc/systemd/network/10-bc250.network
EOF
chmod 755 /usr/local/bin/bc250-net-select

cat > /usr/local/bin/bc250-net-fallback <<EOF
#!/usr/bin/env bash
GW="$STATIC_GW"; IFACE="$IFACE"; WAIT=$FALLBACK_WAIT_S
for ((i=0; i<WAIT; i++)); do
  ping -c1 -W1 -I "\$IFACE" "\$GW" >/dev/null 2>&1 && { echo "static ok"; exit 0; }
  sleep 1
done
echo "Gateway \$GW nicht erreichbar -> DHCP-Fallback"
/usr/local/bin/bc250-net-select dhcp
networkctl reload
networkctl reconfigure "\$IFACE"
EOF
chmod 755 /usr/local/bin/bc250-net-fallback

cat > /etc/systemd/system/bc250-net-static.service <<'EOF'
[Unit]
Description=BC250: statisches Netzprofil vor networkd setzen
Before=systemd-networkd.service
DefaultDependencies=no
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/bc250-net-select static

[Install]
WantedBy=sysinit.target
EOF

cat > /etc/systemd/system/bc250-net-fallback.service <<'EOF'
[Unit]
Description=BC250: DHCP-Fallback wenn Gateway nicht erreichbar
After=systemd-networkd.service
Wants=systemd-networkd.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/bc250-net-fallback

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable bc250-net-static.service bc250-net-fallback.service

# Bootstrap-DHCP erst entfernen, wenn neues Setup aktiv ist
/usr/local/bin/bc250-net-select static
rm -f /etc/systemd/network/99-bootstrap-dhcp.network
phase_done 2
warn "Nach 'systemctl restart systemd-networkd' wechselt die IP auf ${STATIC_IP%/*}."
warn "SSH-Session bricht ab → neu verbinden mit der statischen IP."
