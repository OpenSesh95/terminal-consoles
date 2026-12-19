#!/bin/bash
# lib.sh — shared helpers for the terminal consoles. Sourced, not run.
# Config (environment):
#   CONSOLES_DIR        state/cache/outbox directory (default: $HOME/consoles)
#   TERMINAL_FEED_BASE  feed service base URL     (default: http://127.0.0.1:8795)
DIR="${CONSOLES_DIR:-$HOME/consoles}"
FEED_BASE="${TERMINAL_FEED_BASE:-http://127.0.0.1:8795}"
mkdir -p "$DIR"
FEEDOK=0; FEEDMS=''; FEEDAGE=''; FEEDCACHE=''

setW() { # live terminal width, clamped to [40, 100]
  W=$({ stty size </dev/tty; } 2>/dev/null | awk '{print $2}')
  [ -z "$W" ] && W=$(tput cols 2>/dev/null || echo 80)
  [ "$W" -gt 100 ] && W=100; [ "$W" -lt 40 ] && W=40; W=$((W-1))
}

# GNU stat first: BSD-style -f means "filesystem status" to GNU stat.
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }
file_age_min() { echo $(( ($(date +%s) - $(file_mtime "$1")) / 60 )); }

# fetch_feed <name> — pull $FEED_BASE/suite/<name> into $DIR/feed-<name>.json
# (atomically). Sets FEEDOK / FEEDMS (round-trip ms) / FEEDAGE (snapshot age s).
fetch_feed() {
  local body t
  FEEDCACHE="$DIR/feed-$1.json"
  body=$(curl -s -m 4 -w $'\n%{time_total}' "$FEED_BASE/suite/$1" 2>/dev/null) || { FEEDOK=0; return 1; }
  t=${body##*$'\n'}
  printf '%s' "${body%$'\n'*}" > "$FEEDCACHE.tmp" || { FEEDOK=0; return 1; }
  # Reject anything that is not a snapshot envelope before it replaces the cache.
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert "payload" in d' \
    "$FEEDCACHE.tmp" 2>/dev/null || { rm -f "$FEEDCACHE.tmp"; FEEDOK=0; return 1; }
  mv "$FEEDCACHE.tmp" "$FEEDCACHE"
  FEEDMS=$(awk -v t="$t" 'BEGIN{printf "%d", t*1000}')
  FEEDAGE=$(python3 -c 'import json,sys,time; print(int(time.time()-json.load(open(sys.argv[1]))["produced_at"]))' "$FEEDCACHE" 2>/dev/null)
  FEEDOK=1
}

feed_line() { # one honest line about where the data came from
  if [ "$FEEDOK" = 1 ]; then
    printf '  feed: %s · rtt %sms · produced %ss ago\n' "$FEED_BASE" "$FEEDMS" "${FEEDAGE:-?}"
  elif [ -s "$FEEDCACHE" ]; then
    printf '  feed: DOWN — showing local cache (age %sm)\n' "$(file_age_min "$FEEDCACHE")"
  else
    printf '  feed: UNMEASURED — unreachable, no cache\n'
  fi
}
