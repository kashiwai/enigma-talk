#!/bin/bash
# Starts the app in a new simulator, takes screenshots and, with servers, goes from the first screen to the chats.
# Usage: scripts/smoke-test.sh <SimpleX.app> <output dir> <with-servers: true|false>
set -euo pipefail
app=$1 out=$2 servers=$3 id=com.enigmatalk.app
mkdir -p "$out"
runtime=com.apple.CoreSimulator.SimRuntime.iOS-$(xcrun --sdk iphonesimulator --show-sdk-version | tr . -)
sim=$(xcrun simctl create enigma com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime")
xcrun simctl boot "$sim"
xcrun simctl bootstatus "$sim" -b
shot() { xcrun simctl io "$sim" screenshot "$out/$1.png"; }
running() { xcrun simctl spawn "$sim" launchctl list | grep -q "$id"; }
xcrun simctl install "$sim" "$app"
xcrun simctl launch "$sim" "$id" -AppleLanguages '(ja)' -AppleLocale ja_JP
sleep 25
shot 1-start
running || { echo "error: the app stopped after its start"; exit 1; }
tree() { axe describe-ui --udid "$sim"; }
tree > "$out/1-start.json"
grep -q 'はじめる' "$out/1-start.json" || { echo "error: the first screen is not shown"; exit 1; }
if [ "$servers" = true ]; then
  axe tap --label '友達に見える名前' --wait-timeout 10 --post-delay 2 --udid "$sim" || axe tap --value '友達に見える名前' --wait-timeout 10 --post-delay 2 --udid "$sim"
  axe type test --udid "$sim"
  sleep 1
  shot 2-name
  axe key 40 --udid "$sim"
  sleep 20
  shot 3-chats
  tree > "$out/3-chats.json"
  running || { echo "error: the app stopped after the name was entered"; exit 1; }
  if grep -qE 'はじめる|サーバーの設定が必要です|設定できませんでした' "$out/3-chats.json"; then
    echo "error: the chats are not shown"
    exit 1
  fi
fi
echo "smoke test passed"
