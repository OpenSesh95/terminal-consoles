#!/bin/bash
# agenda.sh — Agenda console: today + tomorrow on one screen. Read-only gauge.
# Feed-first: pulls the "agenda" snapshot from the feed service. On macOS, a
# slow local Calendar read (osascript, ~1 min) fills the cache in the
# background as fallback. Cache line format: YYYY-MM-DD|HH:MM|summary|calendar
# Usage: agenda.sh [--once]
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
CACHE="$DIR/agenda-cache.txt"

fetch_bg() { # macOS only; no-op elsewhere
  command -v osascript >/dev/null 2>&1 || return 1
  ( osascript - >"$CACHE.tmp" 2>/dev/null <<'EOF'
  set out to ""
  tell application "Calendar"
    set d0 to current date
    set hours of d0 to 0
    set minutes of d0 to 0
    set seconds of d0 to 0
    set dEnd to d0 + (2 * days)
    repeat with c in calendars
      try
        set evs to (every event of c whose start date >= d0 and start date < dEnd)
        repeat with e in evs
          set sd to start date of e
          set mm to (month of sd as integer) as string
          if (count mm) is 1 then set mm to "0" & mm
          set dd to (day of sd) as string
          if (count dd) is 1 then set dd to "0" & dd
          set hh to (hours of sd) as string
          if (count hh) is 1 then set hh to "0" & hh
          set mi to (minutes of sd) as string
          if (count mi) is 1 then set mi to "0" & mi
          set out to out & (year of sd) & "-" & mm & "-" & dd & "|" & hh & ":" & mi & "|" & (summary of e) & "|" & (name of c) & linefeed
        end repeat
      end try
    end repeat
  end tell
  return out
EOF
  [ -s "$CACHE.tmp" ] && mv "$CACHE.tmp" "$CACHE" ) >/dev/null 2>&1 &
}

try_feed() {
  fetch_feed agenda || return 1
  python3 - "$FEEDCACHE" "$CACHE.tmp" <<'PYEOF' || { FEEDOK=0; return 1; }
import json, sys
d = json.load(open(sys.argv[1]))
with open(sys.argv[2], "w") as f:
    for e in d["payload"]["events"]:
        f.write("|".join([e["date"], e["time"], e["summary"], e["calendar"]]) + "\n")
PYEOF
  mv "$CACHE.tmp" "$CACHE"
}

tomorrow() { date -v+1d +%F 2>/dev/null || date -d tomorrow +%F; }

render() {
  setW
  [ "$1" = "--once" ] || clear
  printf '════ AGENDA · %s ════\n' "$(date '+%a %Y-%m-%d %H:%M %Z')"
  feed_line
  if [ ! -s "$CACHE" ]; then
    echo '  calendar: UNMEASURED — no feed snapshot and no local cache yet'
    echo '  (macOS: a background Calendar fetch is in flight; r re-checks)'
  else
    printf '  cache age: %sm\n\n' "$(file_age_min "$CACHE")"
    sort "$CACHE" | awk -F'|' -v t="$(date +%F)" -v tm="$(tomorrow)" -v w="$W" '
      $1==t && !pt {print "── TODAY ──"; pt=1}
      $1==tm && !pm {print "── TOMORROW ──"; pm=1}
      $1==t || $1==tm {line="  " $2 "  " $3; if (w>=70) line=line "  [" $4 "]"; print substr(line,1,w)}
      END {if (!pt) print "── TODAY ──\n  (none)"; if (!pm) print "── TOMORROW ──\n  (none)"}'
  fi
  printf '\n  r refresh view · f force re-fetch · p passive · Ctrl-B D detach\n'
}

try_feed || fetch_bg
if [ "$1" = "--once" ]; then render --once; exit 0; fi
LASTFETCH=$(date +%s)
while true; do
  render
  printf '  cmd: '; read -t 60 cmd || true
  case "$cmd" in
    f) try_feed || fetch_bg; LASTFETCH=$(date +%s); echo '  re-fetch started'; sleep 1 ;;
    p|q) read -t 300 -n 1 k ;;
    *) : ;;
  esac
  if [ $(( $(date +%s) - LASTFETCH )) -gt 600 ]; then try_feed || fetch_bg; LASTFETCH=$(date +%s); fi
done
