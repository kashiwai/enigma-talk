#!/bin/bash
# Packs the simulator app without the server settings, so that it can be downloaded by anyone.
# Usage: ENIGMA_SERVERS=... scripts/package-simulator.sh <SimpleX.app> <output zip>
set -euo pipefail
work=$(mktemp -d)
app="$work/enigma talk.app"
ditto "$1" "$app"
for key in EnigmaSMP EnigmaXFTP EnigmaICE; do
  plutil -replace "$key" -string "" "$app/Info.plist"
done
# stop if any address, or the password in it, is still anywhere in the app
while IFS= read -r line; do
  line=$(printf '%s' "$line" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  [ -n "$line" ] || continue
  secret=$(printf '%s' "$line" | sed -nE 's#^[a-z]+:(//)?[^:@]+:([^@]+)@.*#\2#p')
  for text in "$line" "$secret"; do
    [ "${#text}" -ge 8 ] || continue
    if LC_ALL=C grep -rqF -- "$text" "$app"; then
      echo "error: the app still holds a server setting" >&2
      exit 1
    fi
  done
done <<< "${ENIGMA_SERVERS:-}"
codesign --force --sign - --preserve-metadata=entitlements "$app"
ditto -c -k --keepParent "$app" "$2"
ls -l "$2"
