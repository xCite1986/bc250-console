#!/usr/bin/env bash
# Phase 7 – Temperaturabhängiges OC.
#   Menü/Leerlauf : GPU-Governor (dynamisch, sparsam)
#   Spielstart    : Governor AUS (Kyty Native-Modus + GPU-Reset-Hänger),
#                   festes Profil je nach Starttemperatur,
#                   SMU-Temperaturlimit als Hardware-Bremse,
#                   Watchdog beendet das Spiel bei Übertemperatur.
#   Spielende     : Governor wieder AN.
source "$(dirname "$0")/lib.sh"
need_root

# --- Governor ---------------------------------------------------------
log "GPU-Governor installieren"
if ! systemctl list-unit-files | grep -q "^$GOVERNOR_SERVICE"; then
  sudo -u "$CONSOLE_USER" paru -S --noconfirm --needed "$GOVERNOR_SERVICE" \
  || sudo -u "$CONSOLE_USER" paru -S --noconfirm --needed cyan-skillfish-governor \
  || warn "TODO(Claude Code): Governor manuell bauen (github.com/filippor/cyan-skillfish-governor, Branch smu) und GOVERNOR_SERVICE anpassen"
fi

GCONF=/etc/$GOVERNOR_SERVICE/config.toml
if [[ -f $GCONF ]]; then
  cp -n "$GCONF" "$GCONF.orig"
  # TODO(Claude Code): Schlüssel gegen die installierte Version prüfen.
  cat > "$GCONF" <<'EOF'
# Menü-/Leerlaufprofil (40 CU) – bewusst konservativ
min_frequency = 1000
max_frequency = 1500
min_voltage   = 750
max_voltage   = 900

[[safe-points]]
frequency = 350
voltage   = 700

[[safe-points]]
frequency = 1500
voltage   = 900
EOF
fi
systemctl enable --now "$GOVERNOR_SERVICE" || warn "Governor-Service startet nicht"

# --- SMU-Temperaturlimit (bc250_smu_oc) -------------------------------
SMU=/home/$CONSOLE_USER/build/bc250_smu_oc
[[ -d $SMU ]] || sudo -u "$CONSOLE_USER" git clone https://github.com/bc250-collective/bc250_smu_oc.git "$SMU"
warn "TODO(Claude Code): bc250_smu_oc README lesen, installieren und mit '-t $SMU_TEMP_LIMIT -k'"
warn "  ein konservatives Profil erzeugen (CPU-OC erst NACH Stabilitätstest mit 8 Kernen)."
warn "  Danach bc250-apply als Boot-Service einrichten."

# --- Root-Helfer ------------------------------------------------------
install -d /etc/bc250
cp "$ROOT_DIR/config/bc250.conf" /etc/bc250/bc250.conf
install -m755 "$ROOT_DIR/files/bc250-oc"       /usr/local/bin/bc250-oc
install -m755 "$ROOT_DIR/files/bc250-watchdog" /usr/local/bin/bc250-watchdog
install -m755 "$ROOT_DIR/files/kyty-run"       /usr/local/bin/kyty-run

cat > /etc/sudoers.d/50-bc250-oc <<EOF
$CONSOLE_USER ALL=(root) NOPASSWD: /usr/local/bin/bc250-oc
EOF
chmod 440 /etc/sudoers.d/50-bc250-oc
visudo -cf /etc/sudoers.d/50-bc250-oc

log "Selbsttest: Profilwahl (ohne Anwenden)"
/usr/local/bin/bc250-oc dry-run
phase_done 7
