#!/bin/bash
# burn.sh — Burn console: month-to-date spend vs a review trigger, as an
# instrument. Read-only gauge. Any figure the snapshot does not carry prints
# UNMEASURED — this screen never computes a total it was not given, and
# components are never summed into a total.
# Snapshot format (burn-data.tsv): key|value lines (as_of · trigger ·
# mtd_total · basis), then a '==' line, then class|amount|note rows.
# Usage: burn.sh [--once]
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
DATA="$DIR/burn-data.tsv"

try_feed() {
  fetch_feed burn || return 1
  python3 - "$FEEDCACHE" "$DATA.tmp" <<'PYEOF' || { FEEDOK=0; return 1; }
import json, sys
d = json.load(open(sys.argv[1]))
open(sys.argv[2], "w").write(d["payload"]["tsv"])
PYEOF
  mv "$DATA.tmp" "$DATA"
}

bar() { local p=$1 i filled s=''
  filled=$(awk -v p="$p" 'BEGIN{printf "%d", p*20/100}')
  [ "$filled" -gt 20 ] && filled=20
  for ((i=0;i<20;i++)); do [ $i -lt $filled ] && s+='█' || s+='░'; done
  printf '%s' "$s"
}

render() {
  setW
  try_feed
  [ "$1" = "--once" ] || clear
  printf '════ BURN · %s ════\n' "$(date '+%a %Y-%m-%d %H:%M %Z')"
  feed_line
  if [ ! -s "$DATA" ]; then echo '  burn data: UNMEASURED — no snapshot file'; return; fi
  local asof trigger total basis
  asof=$(awk -F'|' '$1=="as_of"{print $2}' "$DATA")
  trigger=$(awk -F'|' '$1=="trigger"{print $2}' "$DATA")
  total=$(awk -F'|' '$1=="mtd_total"{print $2}' "$DATA")
  basis=$(awk -F'|' '$1=="basis"{print $2}' "$DATA")
  printf '  snapshot as of: %s\n' "${asof:-UNMEASURED}"
  if [ -n "$total" ] && [ -n "$trigger" ]; then
    local pct; pct=$(awk -v t="$total" -v g="$trigger" 'BEGIN{printf "%d", t*100/g}')
    printf '  MTD $%s of $%s review trigger  [%s] %s%%\n' "$total" "$trigger" "$(bar "$pct")" "$pct"
  else
    printf '  MTD TOTAL: UNMEASURED — no reconciled month total in the snapshot\n' | cut -c1-"$W"
    printf '  review trigger: $%s (a review line, not a ceiling)\n' "${trigger:-UNMEASURED}" | cut -c1-"$W"
  fi
  printf '\n── COMPONENTS (dated reads — not a total) ──\n'
  awk -F'|' '/^==$/{f=1;next} f{printf "  %s  %s  %s\n", $1, $2, $3}' "$DATA" | cut -c1-"$W"
  printf '\n  basis: %s\n' "${basis:-UNMEASURED}" | cut -c1-"$W"
  printf '  r refresh · p passive · Ctrl-B D detach\n'
}

if [ "$1" = "--once" ]; then render --once; exit 0; fi
while true; do
  render
  printf '  cmd: '; read -t 60 cmd || continue
  case "$cmd" in p|q) read -t 300 -n 1 k ;; *) : ;; esac
done
