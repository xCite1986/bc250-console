#!/usr/bin/env bash
# Phase 5 – Modulparameter (40 CU + Kyty), 8-Kern-Unlock, Kernel-Cmdline,
# systemd-boot mit UKI, Timeout 0, Stock-Kernel als Notfall-Eintrag.
source "$(dirname "$0")/lib.sh"
need_root

KVER=$(ls /usr/lib/modules | grep -- bc250 | sort -V | tail -1)
[[ -n $KVER ]] || die "Kein bc250-Kernel installiert (Phase 4?)"
log "Kernel: $KVER"

# --- amdgpu-Optionen -------------------------------------------------
cat > /etc/modprobe.d/bc250.conf <<'EOF2'
# KytyPS5-Native Empfehlung (CU-Konfiguration: /etc/modprobe.d/bc250-cu.conf via bc250-cu-set)
options amdgpu sched_policy=2 vm_update_mode=0 cwsr_enable=0
EOF2
install -d /etc/bc250
cp "$ROOT_DIR/config/bc250.conf" /etc/bc250/bc250.conf
install -m755 "$ROOT_DIR/files/bc250-cu-set"   /usr/local/bin/bc250-cu-set
install -m755 "$ROOT_DIR/files/bc250-cu-guard" /usr/local/bin/bc250-cu-guard
cat > /etc/systemd/system/bc250-cu-guard.service <<'EOF2'
[Unit]
Description=BC250: SMU-Prüfung nach CU-Wechsel (Auto-Rückfall auf 24 CU)
After=systemd-modules-load.service
[Service]
# simple statt oneshot: der 120-s-Probelauf darf den Boot nicht aufhalten
Type=simple
ExecStart=/usr/local/bin/bc250-cu-guard
[Install]
WantedBy=multi-user.target
EOF2
systemctl enable bc250-cu-guard.service
# Erster Boot immer mit 24 CU; CU_MODE wird erst nach bestandenem verify.sh gesetzt
# (Claude Code: Phase 5b = "bc250-cu-set 36" → Reboot → verify → "bc250-cu-set 40" → Reboot → verify)
/usr/local/bin/bc250-cu-set 24 >/dev/null

# amdgpu früh laden, damit Parameter sicher greifen
sed -i 's/^MODULES=(.*)/MODULES=(amdgpu)/' /etc/mkinitcpio.conf

# --- Kernel-Cmdline ---------------------------------------------------
ROOT_UUID=$(findmnt -no UUID /)
CMDLINE="root=UUID=$ROOT_UUID rw quiet loglevel=3 rd.udev.log_level=3 \
systemd.show_status=auto vt.global_cursor_default=0 \
amd_iommu=off iommu=off \
ttm.pages_limit=3670016 \
amdgpu.ppfeaturemask=0xffffffff \
mitigations=off nowatchdog zswap.enabled=1"
echo "$CMDLINE" | tr -s ' ' > /etc/kernel/cmdline
# Notfall-Cmdline: Stock-Kernel, ohne Unlock, mit Ausgabe
echo "root=UUID=$ROOT_UUID rw amd_iommu=off amdgpu.bc250_cc_write_mode=0 systemd.unit=multi-user.target" \
  > /etc/kernel/cmdline-fallback

# --- UKI-Presets -----------------------------------------------------
install -d /boot/EFI/Linux
cat > /etc/mkinitcpio.d/$KERNEL_PKGBASE.preset <<EOF
ALL_kver="/boot/vmlinuz-$KERNEL_PKGBASE"
PRESETS=('default')
default_uki="/boot/EFI/Linux/bc250.efi"
default_options="--cmdline /etc/kernel/cmdline"
EOF
cat > /etc/mkinitcpio.d/$KERNEL_FALLBACK.preset <<EOF
ALL_kver="/boot/vmlinuz-$KERNEL_FALLBACK"
PRESETS=('default')
default_uki="/boot/EFI/Linux/zz-stock-fallback.efi"
default_options="--cmdline /etc/kernel/cmdline-fallback"
EOF
mkinitcpio -P

# --- systemd-boot ----------------------------------------------------
rm -f /boot/loader/entries/arch-stock.conf
cat > /boot/loader/loader.conf <<'EOF'
default bc250.efi
timeout 0
console-mode keep
editor no
EOF
bootctl update || bootctl install
systemctl enable systemd-boot-update.service
ok "Boot: Timeout 0. Menü erreichbar mit gedrückter Leertaste beim Start."

# --- 8-Kern-Unlock ---------------------------------------------------
if [[ $ENABLE_8CORE == 1 ]]; then
  SRC=/home/$CONSOLE_USER/build/bc250-core-cu-unlock
  [[ -d $SRC ]] || sudo -u "$CONSOLE_USER" git clone https://github.com/GabriWar/bc250-core-cu-unlock.git "$SRC"
  ( cd "$SRC" && ./bc250-8core-unlock.sh status && ./bc250-8core-unlock.sh install )
  warn "8-Kern-Mask ist flüchtig: Service setzt sie spät im Boot, aktiv erst nach WARM-Reboot."
  warn "Kaltstart = 6 Kerne bis zum nächsten Warm-Reboot. KEIN Auto-Reboot einbauen"
  warn "(frühere Version hat Boards in Bootloops geschickt). Alternative: EFI-Pre-Boot-Unlock prüfen."
  warn "Empfohlen: ACPI-Fix (bc250-acpi-fix.sh) für C-States der CPUs 12–15 – README prüfen."
fi

# --- Swapfile (zswap davor) – hilft bei 14 GiB GTT + Spielen > 8 GiB --
if [[ ! -f /swapfile ]]; then
  log "Swapfile 16 GiB"
  mkswap -U clear --size 16G --file /swapfile
  echo "/swapfile none swap defaults,pri=10 0 0" >> /etc/fstab
  swapon /swapfile
fi

phase_done 5
log "Jetzt reboot. Danach: scripts/verify.sh"
