#!/bin/bash
# wire.sh — Wire console: lane status + live items from a monitor's live.json
# (served as the "wire" feed snapshot), plus an optional digest file
# ($CONSOLES_DIR/wire-digest.tsv; absent = UNMEASURED, never invented).
# The only write is its own outbox ($CONSOLES_DIR/wire-outbox.jsonl):
# reactions ack · flag · deep-dive, one JSON object per act, for an external
# sync to apply. Usage: wire.sh [--once]
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
OUTBOX="$DIR/wire-outbox.jsonl"; DIGEST="$DIR/wire-digest.tsv"; CACHE="$DIR/wire-live.json"
touch "$OUTBOX"

esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

fetch() {
  fetch_feed wire || return 1
  python3 - "$FEEDCACHE" "$CACHE" <<'PYEOF' || { FEEDOK=0; return 1; }
import json, sys
d = json.load(open(sys.argv[1]))
json.dump(d["payload"]["live"], open(sys.argv[2], "w"))
PYEOF
}

render() {
  setW
  [ -s "$CACHE" ] || fetch
  [ "$1" = "--once" ] || clear
  printf '════ WIRE · %s ════\n' "$(date '+%a %H:%M:%S %Z')"
  feed_line
  python3 - "$CACHE" "$W" <<'PYEOF'
import json, sys
path, W = sys.argv[1], int(sys.argv[2])
try:
    d = json.load(open(path))
except Exception:
    print('  monitor: UNMEASURED — live.json unreadable'); sys.exit()
print(f"  live.json generated_at {d.get('generated_at','?')}")
print('── LANES ────────────────────────────────')
for f in d.get('feeds', []):
    print(f"  {f['id']:<16} {f.get('status','?'):<12} {len(f.get('items',[])):>3} items · {str(f.get('as_of','?'))[11:19]}Z"[:W])
print('── WIRE (raw monitor items) ──')
n = 0
for f in d.get('feeds', []):
    for it in f.get('items', [])[:2]:
        n += 1
        if 'symbol' in it:
            pc = it.get('prev_close') or 0; pr = it.get('price') or 0
            chg = ((pr-pc)/pc*100) if pc else 0
            txt = f"{it['symbol']} {pr} ({chg:+.2f}%)"
        else:
            txt = it.get('title') or it.get('name') or it.get('headline') or it.get('label') or str(it)[:60]
        print(f"  {n:>2}. [{f['id']}] {txt}"[:W])
        if n >= 10: break
    if n >= 10: break
PYEOF
  printf '── DIGEST ───────────────────────────────\n'
  if [ -s "$DIGEST" ]; then
    head -1 "$DIGEST" | cut -c1-"$W"
    local i=0
    while IFS='|' read -r kind text; do
      [ -z "$kind" ] && continue; i=$((i+1))
      printf '  E%d. [%s] %s\n' "$i" "$kind" "$text" | cut -c1-"$W"
    done <<EOF
$(tail -n +2 "$DIGEST")
EOF
  else
    echo '  digest: UNMEASURED (no digest file — the wire above is raw monitor data)'
  fi
  grep -q '"via":"terminal"' "$OUTBOX" && printf '  ◐ reactions pending sync: %s\n' "$(grep -c . "$OUTBOX")"
  printf '  ACT: wire # or E# + Enter → a ack · f flag · d deep-dive · r refresh · p passive\n'
}

act() { # $1 = target label (e.g. wire-3 / digest-2)
  printf '\n  ▸ %s\n  action (a/f/d, Enter=back): ' "$1"; read -r a; [ -z "$a" ] && return
  local name=''
  case "$a" in a) name=ack;; f) name=flag;; d) name=deep-dive;; *) echo '  unknown action'; sleep 1; return;; esac
  printf '  note (optional): '; read -r note
  printf '{"ts":"%s","target":"%s","action":"%s","note":"%s","via":"terminal"}\n' \
    "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$1" "$name" "$(esc "$note")" >> "$OUTBOX"
  printf '  ✓ %s recorded on %s — applies at next sync.\n' "$name" "$1"; sleep 2
}

fetch
if [ "$1" = "--once" ]; then render --once; exit 0; fi
MODE=interactive
while true; do
  render
  if [ "$MODE" = passive ]; then read -t 45 -n 1 k && MODE=interactive
  else
    printf '  cmd: '; read -t 45 cmd || { fetch; continue; }
    case "$cmd" in
      r|'') fetch ;;
      p|q) MODE=passive ;;
      E[0-9]*|e[0-9]*) act "digest-${cmd#[Ee]}" ;;
      *[0-9]*) act "wire-$cmd" ;;
      *) echo '  number, E#, r or p'; sleep 1 ;;
    esac
  fi
done
