#!/bin/bash
# Writes apps/ios/Local.xcconfig from the four server addresses in ENIGMA_SERVERS (one per line: smp, xftp, stun, turn).
# Usage: ENIGMA_SERVERS=... scripts/write-config.sh <simplex-chat checkout>
# The file holds passwords: it is written only into the checkout, never printed, committed or uploaded.
set -euo pipefail
out=$1/apps/ios/Local.xcconfig
pick() { printf '%s\n' "${ENIGMA_SERVERS:-}" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -E "$1" | paste -sd ' ' - || true; }
# in an xcconfig // starts a comment, so it is written as /$()/
esc() { sed 's#//#/$()/#g'; }
smp=$(pick '^smp://[A-Za-z0-9_=-]+(:[^@ ]+)?@[^ ]+$')
xftp=$(pick '^xftp://[A-Za-z0-9_=-]+(:[^@ ]+)?@[^ ]+$')
ice=$(pick '^(stun|stuns|turn|turns):[^ ]+$')
missing=
[ -n "$smp" ] || missing="$missing smp"
[ -n "$xftp" ] || missing="$missing xftp"
[ -n "$ice" ] || missing="$missing stun/turn"
if [ -n "$missing" ]; then
  if [ "${ENIGMA_ALLOW_NO_SERVERS:-}" != yes ]; then
    echo "error: ENIGMA_SERVERS has no valid line for:$missing" >&2
    exit 1
  fi
  echo "building without servers: the app opens but cannot be started"
fi
umask 077
{
  echo "ENIGMA_TEAM_ID = ${ENIGMA_TEAM_ID:-}"
  echo "ENIGMA_SMP = $(printf '%s' "$smp" | esc)"
  echo "ENIGMA_XFTP = $(printf '%s' "$xftp" | esc)"
  echo "ENIGMA_ICE = $(printf '%s' "$ice" | esc)"
  echo "ENIGMA_SOURCE_URL = $(printf '%s' "${ENIGMA_SOURCE_URL:-https://github.com/simplex-chat/simplex-chat}" | esc)"
} > "$out"
echo "wrote Local.xcconfig"
