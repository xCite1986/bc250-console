#!/usr/bin/env bash
# Phase 9 – Aufräumen & Härtung. Erst ausführen, wenn alles läuft.
source "$(dirname "$0")/lib.sh"
need_root

log "Setup-NOPASSWD entfernen (bc250-oc-Regel bleibt)"
rm -f /etc/sudoers.d/90-bc250-setup
# Für spätere Wartung per SSH: Passwort für $CONSOLE_USER setzen oder root-Key nutzen.
warn "Wartung danach: ssh root@<IP> (Key) – sudo für $CONSOLE_USER nur noch für bc250-oc."

log "Paket-Cache leeren, Build-Artefakte behalten"
paccache -rk1 2>/dev/null || pacman -Sc --noconfirm

log "Hinweis Updates"
warn "linux-bc250 aktualisiert sich NICHT über pacman. Neuer Kernel = Phase 4 erneut."
warn "Mesa-Updates nach jedem 'pacman -Syu' mit scripts/verify.sh gegenprüfen."

phase_done 9
systemd-analyze || true
