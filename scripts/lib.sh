#!/usr/bin/env bash
# Gemeinsame Funktionen – wird von allen Phasen-Skripten gesourct.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
[[ -f "$ROOT_DIR/config/bc250.conf" ]] || {
  echo "config/bc250.conf fehlt: cp config/bc250.conf.example config/bc250.conf und ausfüllen" >&2; exit 1; }
# shellcheck source=../config/bc250.conf.example
source "$ROOT_DIR/config/bc250.conf"

STATE_FILE="/var/lib/bc250-setup/state"

log()  { printf '\e[1;34m[%s]\e[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
ok()   { printf '\e[1;32m[ OK ]\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m[WARN]\e[0m %s\n' "$*" >&2; }
die()  { printf '\e[1;31m[FAIL]\e[0m %s\n' "$*" >&2; exit 1; }

need_root() { [[ $EUID -eq 0 ]] || die "Als root ausführen."; }

check_placeholders() {
  local v
  for v in "$@"; do
    [[ "${!v}" == *"<"* ]] && die "Config-Wert $v ist noch Platzhalter: ${!v}"
  done
  return 0
}

phase_done() { mkdir -p "$(dirname "$STATE_FILE")"; echo "$1 $(date -Is)" >> "$STATE_FILE"; ok "Phase $1 abgeschlossen"; }
phase_is_done() { [[ -f $STATE_FILE ]] && grep -q "^$1 " "$STATE_FILE"; }

detect_iface() {
  if [[ "$NET_IFACE" != "auto" ]]; then echo "$NET_IFACE"; return; fi
  local i
  for i in /sys/class/net/*; do
    i=$(basename "$i")
    [[ $i == lo ]] && continue
    [[ -d /sys/class/net/$i/wireless ]] && continue
    [[ -e /sys/class/net/$i/device ]] && { echo "$i"; return; }
  done
  die "Kein kabelgebundenes Interface gefunden"
}

gpu_hwmon() {
  local h
  for h in /sys/class/drm/card*/device/hwmon/hwmon*; do
    [[ -f $h/temp1_input ]] && { echo "$h"; return; }
  done
  return 1
}

gpu_dev() {
  local d
  for d in /sys/class/drm/card*/device; do
    [[ -f $d/pp_od_clk_voltage ]] && { echo "$d"; return; }
  done
  return 1
}

gpu_temp_c() { echo $(( $(cat "$(gpu_hwmon)/temp1_input") / 1000 )); }
