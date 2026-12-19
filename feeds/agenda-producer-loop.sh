#!/bin/bash
# agenda-producer-loop.sh — supervisor loop for the agenda producer.
# On macOS, launchd jobs can block on Calendar privacy (TCC) consent with no
# UI to grant it; running the producer from a logged-in terminal session
# (e.g. a tmux window) inherits that session's consent instead.
# Cadence: AGENDA_INTERVAL seconds (default 1200; keep under the TTL).
HERE="$(cd "$(dirname "$0")" && pwd)"
while true; do
  bash "$HERE/agenda_producer.sh" >> "${AGENDA_LOG:-/tmp/agenda-producer.log}" 2>&1 || true
  sleep "${AGENDA_INTERVAL:-1200}"
done
