#!/bin/bash
#
# StillOn heartbeat verifier — analyses a heartbeat log and reports whether the
# Mac stayed awake continuously.
#
# Usage:
#   Tools/verify_heartbeat.sh ~/Desktop/stillon-heartbeat.log [max_gap_seconds]
#
# Exit codes: 0 = no gaps, 1 = gaps detected, 2 = unusable log.
#
set -u

FILE="${1:-$HOME/Desktop/stillon-heartbeat.log}"
MAX_GAP="${2:-15}"

if [ ! -s "$FILE" ]; then
  echo "No heartbeat log at $FILE"
  exit 2
fi

count=0
gaps=0
gap_total=0
worst=0
worst_from=0
worst_to=0
first=0
prev=0

while read -r ts _rest; do
  case "$ts" in
    ''|*[!0-9]*) continue ;;
  esac
  if [ "$count" -eq 0 ]; then
    first=$ts
    prev=$ts
    count=1
    continue
  fi
  gap=$((ts - prev))
  count=$((count + 1))
  if [ "$gap" -gt "$MAX_GAP" ]; then
    gaps=$((gaps + 1))
    gap_total=$((gap_total + gap))
    printf "  GAP  %5ds between %s and %s\n" \
      "$gap" "$(date -r "$prev" +%H:%M:%S)" "$(date -r "$ts" +%H:%M:%S)"
    if [ "$gap" -gt "$worst" ]; then
      worst=$gap
      worst_from=$prev
      worst_to=$ts
    fi
  fi
  prev=$ts
done < "$FILE"

if [ "$count" -lt 2 ]; then
  echo "Not enough samples in $FILE"
  exit 2
fi

duration=$((prev - first))
echo
echo "StillOn heartbeat report"
printf "  samples        : %d\n" "$count"
printf "  covered        : %dm %02ds\n" "$((duration / 60))" "$((duration % 60))"
printf "  expected rate  : 1 sample / 5s\n"
printf "  gaps > %2ds     : %d\n" "$MAX_GAP" "$gaps"

if [ "$gaps" -gt 0 ]; then
  printf "  longest gap    : %ds (%s → %s)\n" \
    "$worst" "$(date -r "$worst_from" +%H:%M:%S)" "$(date -r "$worst_to" +%H:%M:%S)"
  printf "  total slept    : %ds\n" "$gap_total"
  echo
  echo "VERDICT: the machine SLEPT during this window."
  exit 1
fi

echo
echo "VERDICT: no suspension detected. The process ran continuously."
exit 0
