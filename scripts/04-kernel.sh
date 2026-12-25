#!/usr/bin/env bash
# Phase 4 – Eigener Kernel "linux-bc250":
#   - Arch-Stock-PKGBUILD als Basis
#   - duggasco 40-CU-Patch (amdgpu, Modulparameter bc250_cc_write_mode)
#   - KytyPS5 amdgpu-Patches aus tools/bc250-amdgpu (falls vorhanden)
#   - optional: Patches aus files/kernel-patches/*.patch
# Läuft als root, Build selbst als $CONSOLE_USER. Dauer auf BC-250: ~1–2 h.
source "$(dirname "$0")/lib.sh"
need_root

BUILD=/home/$CONSOLE_USER/build
PATCHDIR=$BUILD/patches
sudo -u "$CONSOLE_USER" mkdir -p "$BUILD" "$PATCHDIR"
cd "$BUILD"

as_user() { sudo -u "$CONSOLE_USER" bash -c "set -e; cd '$BUILD'; $*"; }

log "Quellen holen"
as_user '[[ -d linux ]] || git clone https://gitlab.archlinux.org/archlinux/packaging/packages/linux.git'
as_user '[[ -d bc250-40cu-unlock ]] || git clone https://github.com/duggasco/bc250-40cu-unlock.git'
as_user "[[ -d KytyPS5-Native ]] || git clone --depth 1 https://github.com/$KYTY_REPO.git"
as_user '[[ -d bc250-core-cu-unlock ]] || git clone https://github.com/GabriWar/bc250-core-cu-unlock.git'

# --- Patches einsammeln ---------------------------------------------
rm -f "$PATCHDIR"/*.patch
cp bc250-40cu-unlock/patch/bc250-40cu-amdgpu.patch "$PATCHDIR/10-bc250-40cu.patch"

KYTY_AMD=KytyPS5-Native/tools/bc250-amdgpu
if [[ -d $KYTY_AMD ]]; then
  log "Kyty-amdgpu-Tool gefunden – Inhalt:"
  ls -la "$KYTY_AMD"
  i=20
  for p in "$KYTY_AMD"/*.patch "$KYTY_AMD"/patches/*.patch; do
    [[ -f $p ]] || continue
    cp "$p" "$PATCHDIR/${i}-kyty-$(basename "$p")"; i=$((i+1))
  done
  # TODO(Claude Code): README in $KYTY_AMD lesen. Falls es ein DKMS-Modul
  # statt Patches ist, hier NICHT patchen, sondern in Phase 5 per DKMS bauen
  # und auf Kompatibilität mit dem 40-CU-Patch prüfen.
else
  warn "Kein $KYTY_AMD – Kyty läuft dann mit Modulparametern statt Patch."
fi
for p in "$ROOT_DIR"/files/kernel-patches/*.patch; do
  [[ -f $p ]] && cp "$p" "$PATCHDIR/50-$(basename "$p")"
done
chown -R "$CONSOLE_USER": "$PATCHDIR"
ls -1 "$PATCHDIR"

# --- PKGBUILD anpassen ----------------------------------------------
log "PKGBUILD → $KERNEL_PKGBASE"
as_user 'cd linux && git checkout -- PKGBUILD && git pull --ff-only'
P=linux/PKGBUILD
sed -i "s/^pkgbase=linux$/pkgbase=$KERNEL_PKGBASE/" "$P"
# Doku-Paket weglassen (spart Build-Zeit und Abhängigkeiten)
sed -i 's/^\(\s*\)make htmldocs.*$/\1true # htmldocs disabled/' "$P"
sed -i 's/"\$pkgbase-docs"//' "$P"

# Patch-Anwendung in prepare() einhängen.
# 40-CU-Patch: laut README "patch -p5" relativ zu drivers/gpu/drm/amd/amdgpu
cat >> "$P" <<'EOF'

_bc250_orig_prepare="$(declare -f prepare)"
eval "${_bc250_orig_prepare/prepare/_bc250_stock_prepare}"
prepare() {
  _bc250_stock_prepare
  cd "$srcdir/$_srcname"
  local p
  for p in "$startdir"/../patches/*.patch; do
    echo "BC250: wende $(basename "$p") an"
    if [[ $(basename "$p") == 10-bc250-40cu.patch ]]; then
      ( cd drivers/gpu/drm/amd/amdgpu && patch -Np5 --dry-run < "$p" >/dev/null ) \
        && ( cd drivers/gpu/drm/amd/amdgpu && patch -Np5 < "$p" ) \
        || patch -Np1 < "$p"
    else
      patch -Np1 < "$p"
    fi
  done
  # Kernel-Konfiguration: lokaler Feinschliff
  scripts/config --set-str LOCALVERSION "-bc250"
  make olddefconfig
}
EOF

log "PGP-Schlüssel importieren"
as_user 'cd linux && for k in $(source PKGBUILD; echo "${validpgpkeys[@]}"); do gpg --recv-keys "$k" || true; done'

log "Build startet (lange!) – Log: $BUILD/kernel-build.log"
as_user "cd linux && MAKEFLAGS='-j$(nproc)' makepkg -s --noconfirm --cleanbuild 2>&1 | tee ../kernel-build.log"

log "Installation"
pacman -U --noconfirm "$BUILD"/linux/"$KERNEL_PKGBASE"-[0-9]*.pkg.tar.zst \
                      "$BUILD"/linux/"$KERNEL_PKGBASE"-headers-*.pkg.tar.zst

modinfo -k "$(ls /usr/lib/modules | grep bc250 | tail -1)" amdgpu | grep -q bc250_cc_write_mode \
  && ok "amdgpu kennt bc250_cc_write_mode" \
  || die "40-CU-Patch nicht im Modul – Build-Log prüfen"

phase_done 4
