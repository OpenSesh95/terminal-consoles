#!/bin/bash
# smoke.sh — end-to-end check in a throwaway environment:
# producers publish sample snapshots → feed service serves them →
# every console renders one frame (--once) against the live feed.
# No network beyond loopback, no writes outside the temp dir.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
PORT="${SMOKE_PORT:-18795}"
export CONSOLES_DIR="$TMP/consoles"
export FEED_DATA_DIR="$TMP/data"
export TERMINAL_FEED_BASE="http://127.0.0.1:$PORT"
mkdir -p "$CONSOLES_DIR" "$FEED_DATA_DIR"
FAIL=0
check() { # $1=label $2=needle $3=haystack
  if printf '%s' "$3" | grep -qF "$2"; then echo "ok   $1"
  else echo "FAIL $1 (missing: $2)"; FAIL=1; fi
}

echo '== syntax =='
for f in "$ROOT"/consoles/*.sh "$ROOT"/feeds/*.sh; do bash -n "$f" || FAIL=1; done
python3 -m py_compile "$ROOT"/feeds/*.py || FAIL=1
echo 'ok   bash -n + py_compile'

echo '== producers (sample data) =='
BURN_SRC="$ROOT/examples/burn-data.tsv" python3 "$ROOT/feeds/burn_producer.py" >/dev/null || FAIL=1
WIRE_SRC="$ROOT/examples/live.json" python3 "$ROOT/feeds/wire_producer.py" >/dev/null || FAIL=1
# agenda snapshot, built the way agenda_producer.sh builds it (no Calendar here)
python3 - "$FEED_DATA_DIR" <<'PYEOF'
import json, sys, time, datetime, os
today = datetime.date.today().isoformat()
snap = {"produced_at": time.time(), "producer": "smoke", "ttl_seconds": 1800,
        "payload": {"events": [
            {"date": today, "time": "09:00", "summary": "Sample standup", "calendar": "Work"},
            {"date": today, "time": "13:30", "summary": "Sample review", "calendar": "Work"}]}}
json.dump(snap, open(os.path.join(sys.argv[1], "agenda.json"), "w"))
PYEOF
cp "$ROOT/examples/wire-digest.tsv" "$CONSOLES_DIR/wire-digest.tsv"

echo '== feed service =='
FEED_HOST=127.0.0.1 FEED_PORT=$PORT python3 "$ROOT/feeds/feed_service.py" >/dev/null 2>&1 &
SVC=$!
trap 'kill $SVC 2>/dev/null; rm -rf "$TMP"' EXIT
for i in $(seq 1 50); do curl -s -m 1 "$TERMINAL_FEED_BASE/suite/health" >/dev/null && break; sleep 0.1; done
check 'health endpoint'   '"endpoint": "health"' "$(curl -s "$TERMINAL_FEED_BASE/suite/health")"
check 'burn envelope'     '"mtd_total": "87.40"' "$(curl -s "$TERMINAL_FEED_BASE/suite/burn")"
check 'unknown endpoint 404' 'unknown path'      "$(curl -s "$TERMINAL_FEED_BASE/suite/nope")"
check 'path traversal refused' 'unknown path'    "$(curl -s "$TERMINAL_FEED_BASE/suite/..%2f..%2fetc")"

echo '== consoles --once =='
check 'agenda renders'  'Sample standup' "$(bash "$ROOT/consoles/agenda.sh" --once)"
check 'burn renders'    'MTD $87.40 of $200' "$(bash "$ROOT/consoles/burn.sh" --once)"
check 'wire renders'    'Sample headline one' "$(bash "$ROOT/consoles/wire.sh" --once)"
check 'wire digest'     'Example headline' "$(bash "$ROOT/consoles/wire.sh" --once)"
check 'node renders'    'NODE CONSOLE' "$(bash "$ROOT/consoles/node-console.sh" --once)"
check 'nodes renders'   'ALL NODES' "$(NODES='' bash "$ROOT/consoles/nodes.sh" --once)"

echo '== honesty: no total in snapshot -> UNMEASURED, never summed =='
BURN_SRC="$ROOT/examples/burn-data-unmeasured.tsv" python3 "$ROOT/feeds/burn_producer.py" >/dev/null
OUT="$(bash "$ROOT/consoles/burn.sh" --once)"
check 'unmeasured total' 'MTD TOTAL: UNMEASURED' "$OUT"

echo '== honesty: feed down -> cache fallback is announced =='
kill $SVC 2>/dev/null; sleep 0.3
check 'agenda cache fallback' 'feed: DOWN' "$(bash "$ROOT/consoles/agenda.sh" --once)"

if [ "$FAIL" = 0 ]; then echo 'SMOKE PASS'; else echo 'SMOKE FAIL'; exit 1; fi
