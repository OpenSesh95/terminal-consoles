#!/bin/bash
# agenda_producer.sh — macOS Calendar -> "agenda" feed snapshot.
# Calendar truth lives on the Mac: read it via osascript, build a JSON
# snapshot, publish it (local data dir, or ssh push when FEED_PUSH_SSH is
# set — see publish.py). Consumers then pull from the feed service; no
# consumer ever touches Calendar.app. Run on a timer (launchd/cron/tmux
# loop — see agenda-producer-loop.sh for why a loop may beat launchd).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

LINES=$(osascript - 2>/dev/null <<'EOF'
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
)
[ -z "$LINES" ] && { echo 'agenda_producer: no events read' >&2; exit 1; }
printf '%s\n' "$LINES" | FEEDS_DIR="$HERE" AGENDA_TTL="${AGENDA_TTL:-1800}" python3 -c '
import sys, os, json, time
sys.path.insert(0, os.environ["FEEDS_DIR"])
from publish import publish
events = []
for line in sys.stdin:
    parts = line.rstrip("\n").split("|")
    if len(parts) < 4:
        continue
    events.append({"date": parts[0], "time": parts[1],
                   "summary": parts[2], "calendar": parts[3]})
events.sort(key=lambda e: (e["date"], e["time"]))
snap = {"produced_at": time.time(), "producer": "agenda_producer (Calendar via osascript)",
        "ttl_seconds": int(os.environ["AGENDA_TTL"]), "payload": {"events": events}}
print(publish("agenda", snap))
'
