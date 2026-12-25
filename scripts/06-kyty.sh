#!/usr/bin/env bash
# Phase 6 – KytyPS5-Native installieren (Release-Tarball, Fallback: Source-Build).
source "$(dirname "$0")/lib.sh"
need_root

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
log "Neuestes Release von $KYTY_REPO"
URL=$(curl -fsSL "https://api.github.com/repos/$KYTY_REPO/releases/latest" \
      | jq -r '.assets[] | select(.name|test("Linux-x86_64\\.tar\\.gz$")) | .browser_download_url' | head -1)

install -d "$KYTY_DIR"
if [[ -n $URL && $URL != null ]]; then
  log "Lade $URL"
  curl -fL "$URL" -o "$TMP/kyty.tgz"
  tar -xzf "$TMP/kyty.tgz" -C "$TMP"
  SRC=$(dirname "$(find "$TMP" -name kyty_emulator -type f | head -1)")
  [[ -d $SRC ]] || die "kyty_emulator nicht im Tarball"
  rsync -a --delete "$SRC"/ "$KYTY_DIR"/
else
  warn "Kein Release-Asset – baue aus Source"
  B=/home/$CONSOLE_USER/build/KytyPS5-Native
  sudo -u "$CONSOLE_USER" bash -c "
    set -e
    [[ -d $B/.git ]] || git clone https://github.com/$KYTY_REPO.git $B
    cd $B && git pull --ff-only && git submodule update --init --recursive
    # TODO(Claude Code): exakte CMake-Flags aus README übernehmen (Launcher aus, Target kyty_emulator)
    cmake -S . -B build -G Ninja -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_BUILD_TYPE=Release
    ninja -C build kyty_emulator kyty-lodhw"
  find "$B/build" -maxdepth 3 -type f -perm -u+x \( -name kyty_emulator -o -name kyty-lodhw \) \
    -exec cp {} "$KYTY_DIR"/ \;
  cp "$B"/install-helper.sh "$KYTY_DIR"/ 2>/dev/null || true
fi

log "Root-Helper-Service (LOD-Statistik, KFD-TLB-Flush)"
( cd "$KYTY_DIR" && [[ -x install-helper.sh ]] && ./install-helper.sh ) \
  || warn "install-helper.sh fehlt/fehlgeschlagen – README prüfen"

ln -sf "$KYTY_DIR/kyty_emulator" /usr/local/bin/kyty_emulator
[[ -x $KYTY_DIR/kyty_launcher ]] && ln -sf "$KYTY_DIR/kyty_launcher" /usr/local/bin/kyty_launcher

sudo -u "$CONSOLE_USER" mkdir -p "$GAMES_DIR"
kyty_emulator --help | head -40 || true
phase_done 6
