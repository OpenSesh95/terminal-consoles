#!/bin/bash
# nodes.sh — every node on one screen: one-shot SSH vitals per host,
# refreshed every 60s. Read-only. A host that does not answer prints
# OFFLINE with its role. Config:
#   NODES   comma list of ssh-alias:role   e.g. NODES="web:frontend,db:database"
#           (aliases resolve through your ~/.ssh/config; BatchMode, 5s timeout)
# Usage: nodes.sh [--once]
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
SSHOPTS="-o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new"
REMOTE='hostname | cut -d. -f1; uptime | sed "s/.*load average: //;s/.*load averages: //"; free -h 2>/dev/null | awk "NR==2{print \$3\"/\"\$2}"; df -h / | tail -1 | awk "{print \$4\" free\"}"'

probe() {
  local alias="$1" role="$2" out h ld mem dk
  # shellcheck disable=SC2086
  out=$(ssh $SSHOPTS "$alias" "$REMOTE" 2>/dev/null)
  if [ -z "$out" ]; then
    printf '  %-12s OFFLINE — %s\n' "$alias" "$role"
  else
    h=$(echo "$out" | sed -n 1p); ld=$(echo "$out" | sed -n 2p)
    mem=$(echo "$out" | sed -n 3p); dk=$(echo "$out" | sed -n 4p)
    printf '  %-12s %-20s load %-18s mem %-12s disk %s\n' "$alias" "$h" "$ld" "$mem" "$dk"
  fi
}

render() {
  setW
  [ "$1" = "--once" ] || clear
  printf '════════ ALL NODES · %s ════════\n\n' "$(date '+%H:%M:%S %Z')"
  printf '  %-12s %-20s %-23s %-17s %s\n' "ALIAS" "HOST" "LOAD (1/5/15)" "MEM" "DISK"
  printf '  %-12s %-20s load %-18s mem %-12s disk %s\n' "local" \
    "$(hostname | cut -d. -f1)" \
    "$(uptime | sed 's/.*load average: //;s/.*load averages: //;s/ / · /g')" \
    "—" "$(df -h / | tail -1 | awk '{print $4" free"}')"
  if [ -z "$NODES" ]; then
    echo '  (set NODES="alias:role,alias:role" to probe remote hosts)'
  else
    local pair
    for pair in ${NODES//,/ }; do probe "${pair%%:*}" "${pair#*:}"; done
  fi
  printf '\n  detach: Ctrl-B then D\n'
}

if [ "$1" = "--once" ]; then render --once; exit 0; fi
while true; do render; sleep 60; done
