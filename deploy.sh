#!/usr/bin/env bash
# Läuft auf der WORKSTATION (Claude Code). Spiegelt das Repo auf die BC-250
# und führt eine Phase per SSH aus.
#   ./deploy.sh <phase> [host]     z.B. ./deploy.sh 03
#   ./deploy.sh verify
#   ./deploy.sh shell
set -euo pipefail
cd "$(dirname "$0")"
[[ -f config/bc250.conf ]] || { echo "cp config/bc250.conf.example config/bc250.conf und ausfüllen"; exit 1; }
source config/bc250.conf

PHASE=${1:?Phase angeben (01..09|verify|shell)}
HOST=${2:-$TARGET_HOST}
USER_AT="$TARGET_USER@$HOST"
SSH="ssh -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 $USER_AT"
REMOTE=/root/bc250-konsole
[[ $TARGET_USER != root ]] && REMOTE=/home/$TARGET_USER/bc250-konsole

$SSH "mkdir -p $REMOTE"
rsync -az --delete --exclude .git ./ "$USER_AT:$REMOTE/"

SUDO=""; [[ $TARGET_USER != root ]] && SUDO="sudo"
case $PHASE in
  shell)  exec $SSH ;;
  verify) $SSH "bash $REMOTE/scripts/verify.sh" ;;
  *)
    S=$(ls scripts/${PHASE}-*.sh 2>/dev/null | head -1)
    [[ -n $S ]] || { echo "Phase $PHASE unbekannt"; exit 1; }
    # Lange Phasen (Kernel-Build) in tmux, damit SSH-Abbrüche nichts killen
    if [[ $PHASE == 04 ]]; then
      $SSH "command -v tmux >/dev/null || $SUDO pacman -S --noconfirm tmux;
            tmux new -d -s kernel '$SUDO bash $REMOTE/$S 2>&1 | tee /tmp/phase04.log'"
      echo "Kernel-Build läuft in tmux 'kernel'. Fortschritt: $SSH tail -f /tmp/phase04.log"
    else
      $SSH "$SUDO ${CONFIRM_WIPE:+CONFIRM_WIPE=$CONFIRM_WIPE} bash $REMOTE/$S"
    fi ;;
esac
