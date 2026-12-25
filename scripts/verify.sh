#!/usr/bin/env bash
# Prüft den Systemzustand nach jedem Reboot. Exit 0 = alles grün.
source "$(dirname "$0")/lib.sh"
FAIL=0
chk() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else warn "$1"; FAIL=1; fi; }

echo "== Kernel / Boot =="
uname -r
chk "bc250-Kernel aktiv"            "uname -r | grep -q bc250"
chk "IOMMU aus"                     "! dmesg | grep -qi 'AMD-Vi: .*enabled'"
chk "GTT 14 GiB (ttm.pages_limit)"  "grep -q 3670016 /proc/cmdline"

echo "== GPU =="
dmesg | grep -E 'bc250-40cu|active_cu_number' | tail -3 || true
WANT=$(cat /var/lib/bc250-setup/cu-mode 2>/dev/null || echo 24)
chk "$WANT CU laut amdgpu"          "dmesg | grep -Eq 'active_cu_number[^0-9]*$WANT'"
chk "$WANT CU laut RADV"            "RADV_DEBUG=info vulkaninfo --summary 2>&1 | grep -q 'num_cu.*$WANT'"
chk "SMU antwortet"                 "! dmesg | grep -qE \"SMU: I'm not done|Set sclk failed\" && timeout 5 cat /sys/class/drm/card*/device/pp_dpm_sclk"
chk "CU-Guard ohne Fehler"          "[[ ! -f /var/lib/bc250-setup/cu-failed ]]"
cat /sys/module/amdgpu/parameters/sched_policy 2>/dev/null | sed 's/^/sched_policy=/'
cat /sys/module/amdgpu/parameters/cwsr_enable  2>/dev/null | sed 's/^/cwsr_enable=/'

echo "== CPU =="
echo "Kerne online: $(nproc)"
chk "8 Kerne / 16 Threads"          "[[ \$(nproc) -eq 16 ]]"

echo "== Netzwerk =="
ip -br a
chk "Statische IP aktiv"            "ip -br a | grep -q '${STATIC_IP%/*}'"
readlink /etc/systemd/network/10-bc250.network || true

echo "== Thermik =="
sensors 2>/dev/null | grep -E 'edge|Tctl|PPT' || true
[[ $(gpu_temp_c) -lt 80 ]] && ok "GPU-Temp $(gpu_temp_c) °C" || { warn "GPU-Temp $(gpu_temp_c) °C"; FAIL=1; }

echo "== Dienste =="
for s in sshd systemd-networkd bc250-net-fallback bc250-8core-unlock; do
  printf '%-28s %s\n' "$s" "$(systemctl is-active $s 2>/dev/null || true)"
done
exit $FAIL
