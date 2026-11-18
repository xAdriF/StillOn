#!/bin/bash
#
# StillOn heartbeat — writes a timestamp to disk at a fixed interval.
#
# Used to prove that a process really kept running while the MacBook lid was
# closed. A suspended Mac stops writing; a gap in the log is evidence of sleep.
#
# Usage:
#   Tools/heartbeat.sh [duration_seconds] [output_file]
#
# Defaults: 30 minutes, ~/Desktop/stillon-heartbeat.log
#
set -u

DURATION="${1:-1800}"
OUTPUT="${2:-$HOME/Desktop/stillon-heartbeat.log}"
INTERVAL=5

mkdir -p "$(dirname "$OUTPUT")"
: > "$OUTPUT"

echo "StillOn heartbeat"
echo "  file      : $OUTPUT"
echo "  interval  : ${INTERVAL}s"
echo "  duration  : ${DURATION}s"
echo "  started   : $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo
echo "Close the lid now. Press Ctrl-C after opening it again."
echo

START=$(date +%s)
END=$((START + DURATION))
COUNT=0

# Move the process out of the terminal's session so closing the lid/TTY does
# not send it SIGHUP.
trap 'echo; echo "Stopped after $COUNT samples."; exit 0' INT TERM

while [ "$(date +%s)" -lt "$END" ]; do
  NOW=$(date +%s)
  printf '%s %s\n' "$NOW" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" >> "$OUTPUT"
  COUNT=$((COUNT + 1))
  sleep "$INTERVAL"
done

echo "Finished. $COUNT samples written to $OUTPUT"
