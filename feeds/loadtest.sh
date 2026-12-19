#!/bin/bash
# loadtest.sh <base-url> <seconds> <outfile> [burst]
# Sustained phase: round-robin sequential pulls of all endpoints until the
# deadline, one line per request: "<endpoint> <time_total_s> <http_code>".
# Burst phase (arg4=burst): 5 rounds of 30 parallel pulls across endpoints.
BASE=$1; SECS=$2; OUT=$3
: > "$OUT"
end=$(( $(date +%s) + SECS ))
while [ "$(date +%s)" -lt "$end" ]; do
  for ep in wire agenda burn health; do
    curl -s -o /dev/null -m 10 -w "$ep %{time_total} %{http_code}\n" "$BASE/suite/$ep" >> "$OUT"
  done
done
if [ "$4" = "burst" ]; then
  for round in 1 2 3 4 5; do
    for ep in wire agenda burn health; do
      printf '%s\n' "$ep"
    done
  done | xargs -P 30 -I{} sh -c 'curl -s -o /dev/null -m 10 -w "{} %{time_total} %{http_code}\n" "$1/suite/{}"' _ "$BASE" >> "$OUT"
fi
wc -l < "$OUT"
