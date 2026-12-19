#!/bin/bash
# node-console.sh — this node's vitals on one screen. Read-only, refresh 30s.
# Optional checks light up only when configured:
#   NODE_SERVICES   comma list of name=url HTTP health checks
#   NODE_AGENT_RE   regex matched against `launchctl list` (macOS)
#   NODE_LOG        log file to tail (last 3 lines)
#   OLLAMA_URL      local inference endpoint (default http://localhost:11434)
# Usage: node-console.sh [--once]
# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

render() {
  setW
  [ "$1" = "--once" ] || clear
  printf '════════ NODE CONSOLE · %s · %s ════════\n' "$(hostname)" "$(date '+%a %Y-%m-%d %H:%M:%S %Z')"
  printf '\n── NODE ─────────────────────────────────────────\n'
  uptime | sed 's/^ *//'
  pmset -g batt 2>/dev/null | tail -1 | sed 's/^\t/  /'
  df -h / | tail -1 | awk '{printf "  disk: %s free of %s (%s used)\n", $4, $2, $5}'
  memory_pressure 2>/dev/null | grep 'free percentage' | sed 's/^/  memory: /'
  free -h 2>/dev/null | awk 'NR==2{printf "  memory: %s used of %s\n", $3, $2}'
  if command -v tailscale >/dev/null 2>&1; then
    printf '\n── VPN ──────────────────────────────────────────\n'
    printf '  self: %s\n' "$(tailscale ip -4 2>/dev/null | head -1)"
    tailscale status 2>/dev/null | head -6 | sed 's/^/  /'
  fi
  if [ -n "$NODE_SERVICES" ]; then
    printf '\n── SERVICES (HTTP) ──────────────────────────────\n'
    local pair name url code
    for pair in ${NODE_SERVICES//,/ }; do
      name="${pair%%=*}"; url="${pair#*=}"
      code=$(curl -s -m 3 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)
      printf '  %-16s http %s\n' "$name" "${code:-unreachable}"
    done
  fi
  printf '\n── LOCAL INFERENCE ──────────────────────────────\n'
  curl -s -m 2 "${OLLAMA_URL:-http://localhost:11434}/api/tags" 2>/dev/null \
    | grep -o '"name":"[^"]*"' | sed 's/"name":"/  model: /;s/"//' \
    || echo '  ollama: not answering'
  if [ -n "$NODE_AGENT_RE" ] && command -v launchctl >/dev/null 2>&1; then
    printf '\n── AGENTS ───────────────────────────────────────\n'
    launchctl list 2>/dev/null | grep -E "$NODE_AGENT_RE" | awk '{printf "  %-40s pid %s\n", $3, $1}'
  fi
  if [ -n "$NODE_LOG" ] && [ -f "$NODE_LOG" ]; then
    printf '\n── NODE LOG (last 3) ────────────────────────────\n'
    tail -3 "$NODE_LOG" | sed 's/^/  /'
  fi
  printf '\n  detach: Ctrl-B then D · Ctrl-C exits this pane\n'
}

if [ "$1" = "--once" ]; then render --once; exit 0; fi
while true; do render; sleep 30; done
