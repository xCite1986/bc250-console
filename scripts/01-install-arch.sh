#!/usr/bin/env bash
# Phase 1 – Arch-Grundinstallation. Läuft auf der BC-250 im Arch-Live-ISO als root.
# ACHTUNG: löscht $TARGET_DISK vollständig.
source "$(dirname "$0")/lib.sh"
need_root
check_placeholders TARGET_DISK
[[ -d /run/archiso ]] || die "Nicht im Arch-Live-ISO – Abbruch."
[[ -b $TARGET_DISK ]] || die "$TARGET_DISK existiert nicht."

if [[ "${CONFIRM_WIPE:-}" != "$TARGET_DISK" ]]; then
  lsblk -o NAME,SIZE,MODEL,FSTYPE,MOUNTPOINT "$TARGET_DISK"
  die "Sicherheitsbremse: erneut starten mit CONFIRM_WIPE=$TARGET_DISK"
fi

log "Partitioniere $TARGET_DISK (1 GiB ESP + Rest ext4)"
wipefs -af "$TARGET_DISK"
sgdisk --zap-all "$TARGET_DISK"
sgdisk -n1:0:+1G -t1:ef00 -c1:ESP -n2:0:0 -t2:8304 -c2:root "$TARGET_DISK"
partprobe "$TARGET_DISK"; sleep 2
P=""; [[ $TARGET_DISK == *nvme* || $TARGET_DISK == *mmcblk* ]] && P="p"
ESP="${TARGET_DISK}${P}1"; ROOT="${TARGET_DISK}${P}2"

mkfs.fat -F32 -n ESP "$ESP"
mkfs.ext4 -F -L root "$ROOT"
mount -o noatime "$ROOT" /mnt
mount --mkdir "$ESP" /mnt/boot

log "pacstrap"
pacstrap -K /mnt base base-devel linux linux-headers linux-firmware amd-ucode \
  openssh sudo git vim rsync pciutils lm_sensors htop \
  mesa vulkan-radeon vulkan-tools

genfstab -U /mnt >> /mnt/etc/fstab

log "Konfiguration im chroot"
install -d /mnt/root/bc250-konsole
cp -a "$ROOT_DIR"/. /mnt/root/bc250-konsole/
PUBKEYS="$(cat /root/.ssh/authorized_keys 2>/dev/null || true)"

arch-chroot /mnt /bin/bash -e <<EOF
ln -sf /usr/share/zoneinfo/$TIMEZONE /etc/localtime
hwclock --systohc
sed -i 's/^#\(${LOCALE} UTF-8\)/\1/; s/^#\(en_US.UTF-8 UTF-8\)/\1/' /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf
echo "KEYMAP=$KEYMAP" > /etc/vconsole.conf
echo "$HOSTNAME" > /etc/hostname

useradd -m -G wheel,video,render,input,audio -s /bin/bash $CONSOLE_USER
passwd -l $CONSOLE_USER
install -d -m700 -o $CONSOLE_USER -g $CONSOLE_USER /home/$CONSOLE_USER/.ssh
install -d -m700 /root/.ssh
printf '%s\n' "$PUBKEYS" > /root/.ssh/authorized_keys
printf '%s\n' "$PUBKEYS" > /home/$CONSOLE_USER/.ssh/authorized_keys
chown $CONSOLE_USER: /home/$CONSOLE_USER/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys /home/$CONSOLE_USER/.ssh/authorized_keys

# Setup-Phase: sudo ohne Passwort (wird in Phase 9 entfernt)
echo "$CONSOLE_USER ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/90-bc250-setup
chmod 440 /etc/sudoers.d/90-bc250-setup

cat > /etc/ssh/sshd_config.d/10-bc250.conf <<SSH
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
SSH
systemctl enable sshd systemd-networkd systemd-resolved systemd-timesyncd

# multilib aktivieren
sed -i '/^#\[multilib\]/,+1 s/^#//' /etc/pacman.conf
pacman -Sy --noconfirm

# Kein ZRAM (Konflikt mit 512MB-dynamic VRAM)
pacman -Rns --noconfirm zram-generator 2>/dev/null || true
EOF

# Übergangs-Netzwerk: DHCP, damit Phase 2 erreichbar ist
cat > /mnt/etc/systemd/network/99-bootstrap-dhcp.network <<'EOF'
[Match]
Type=ether
[Network]
DHCP=yes
EOF
ln -sf /run/systemd/resolve/stub-resolv.conf /mnt/etc/resolv.conf

# Vorläufiger Bootloader (Phase 5 ersetzt Einträge durch UKI)
arch-chroot /mnt bootctl install
ROOT_UUID=$(blkid -s UUID -o value "$ROOT")
cat > /mnt/boot/loader/entries/arch-stock.conf <<EOF
title   Arch (Stock-Kernel, Bootstrap)
linux   /vmlinuz-linux
initrd  /amd-ucode.img
initrd  /initramfs-linux.img
options root=UUID=$ROOT_UUID rw amd_iommu=off
EOF
echo "default arch-stock.conf" > /mnt/boot/loader/loader.conf

mkdir -p /mnt/var/lib/bc250-setup
echo "1 $(date -Is)" > /mnt/var/lib/bc250-setup/state
ok "Phase 1 fertig. Live-USB abziehen, reboot. Danach per SSH als $CONSOLE_USER (DHCP-IP!)."
