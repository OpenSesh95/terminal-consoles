#!/bin/bash
# launch.sh — the consoles menu. One command, pick a number, land in that
# console. Each console lives in its own tmux window and keeps running when
# you detach (Ctrl-B, D returns you here). q quits the menu only.
# Config: CONSOLES_HOME = directory holding these scripts
#         (default: the directory launch.sh lives in)
HERE="${CONSOLES_HOME:-$(cd "$(dirname "$0")" && pwd)}"
SESSION="${CONSOLES_SESSION:-consoles}"

ensure_session() {
  tmux has-session -t "$SESSION" 2>/dev/null && return
  tmux new-session -d -s "$SESSION" -n wire   "bash $HERE/wire.sh"
  tmux new-window  -t "$SESSION" -n agenda "bash $HERE/agenda.sh"
  tmux new-window  -t "$SESSION" -n burn   "bash $HERE/burn.sh"
  tmux new-window  -t "$SESSION" -n node   "bash $HERE/node-console.sh"
  tmux new-window  -t "$SESSION" -n nodes  "bash $HERE/nodes.sh"
  command -v btop >/dev/null 2>&1 && tmux new-window -t "$SESSION" -n btop "btop"
}

go() { # $1=window
  if [ -n "$TMUX" ]; then tmux switch-client -t "$SESSION:$1"
  else tmux select-window -t "$SESSION:$1" 2>/dev/null; tmux attach -t "$SESSION"; fi
}

command -v tmux >/dev/null 2>&1 || { echo 'tmux is required'; exit 1; }
while true; do
  ensure_session
  clear
  cat <<'EOF'
════════ CONSOLES ════════
    1) wire   — lanes · live items · reactions
    2) agenda — today + tomorrow, one screen
    3) burn   — spend vs review trigger
    4) node   — this node's vitals
    5) nodes  — every node, one screen
    6) btop   — system vitals (if installed)
    q) quit        (inside any console: Ctrl-B then D detaches, it keeps running)
EOF
  printf '\n  pick: '
  read -r pick
  case "$pick" in
    1) go wire ;; 2) go agenda ;; 3) go burn ;;
    4) go node ;; 5) go nodes ;; 6) go btop ;;
    q|Q) break ;;
    *) echo '  no such pick'; sleep 1 ;;
  esac
done
echo 'consoles closed — every console is still running in tmux'
