#!/bin/bash
# enigma talk を、この Mac の iPhone シミュレータで動かします。
# 使い方: bash scripts/run-simulator.sh
#   ENIGMA_SERVERS と ENIGMA_APP_ZIP を渡し --prepare <フォルダ> を付けると、アプリの準備だけをします（自動確認用）。
set -euo pipefail

id=com.enigmatalk.app
url=https://github.com/kashiwai/enigma-talk/releases/download/simulator-preview/enigma-talk-simulator.zip
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stop() { echo; echo "■ $*" >&2; exit 1; }

prepare() { # <app> : サーバーの設定を入れて署名し直す
  local smp xftp ice
  pick() { printf '%s\n' "$servers" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -E "$1" | paste -sd ' ' - || true; }
  smp=$(pick '^smp://[^ ]+@[^ ]+$')
  xftp=$(pick '^xftp://[^ ]+@[^ ]+$')
  ice=$(pick '^(stun|stuns|turn|turns):[^ ]+$')
  { [ -n "$smp" ] && [ -n "$xftp" ] && [ -n "$ice" ]; } || stop "サーバーの4行（smp, xftp, stun, turn）がそろっていません。もう一度実行して、4行まとめて貼り付けてください。"
  plutil -replace EnigmaSMP -string "$smp" "$1/Info.plist"
  plutil -replace EnigmaXFTP -string "$xftp" "$1/Info.plist"
  plutil -replace EnigmaICE -string "$ice" "$1/Info.plist"
  codesign --force --sign - --preserve-metadata=entitlements "$1" 2> /dev/null
}

if [ "${1:-}" = --prepare ]; then
  servers=$ENIGMA_SERVERS
  ditto -x -k "$ENIGMA_APP_ZIP" "$2"
  prepare "$2/enigma talk.app"
  exit 0
fi

[ "$(uname -m)" = arm64 ] || stop "このアプリは Apple シリコン（M1以降）の Mac 用です。"
xcode=$(ls -d /Applications/Xcode*.app 2> /dev/null | head -n 1 || true)
[ -n "$xcode" ] || stop "Xcode が見つかりません。App Store から入れてください。"
export DEVELOPER_DIR="$xcode/Contents/Developer"
xcrun simctl help > /dev/null 2>&1 || stop "Xcode を一度開き、利用規約への同意と追加の準備を済ませてから、もう一度実行してください。"

find_phone() {
  xcrun simctl list devices available -j | python3 -c '
import json, re, sys
found = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if m:
        found += [((int(m[1]), int(m[2])), d["state"] == "Booted", d["name"], d["udid"]) for d in devices if d["name"].startswith("iPhone")]
print(max(found, key=lambda f: (f[1], f[0], f[2]))[3] if found else "")'
}
phone=$(find_phone)
if [ -z "$phone" ]; then
  runtime=$(xcrun simctl list runtimes available | sed -n 's/^iOS .* - \(com\.apple.*iOS[^ ]*\).*/\1/p' | tail -n 1)
  [ -n "$runtime" ] || stop "iPhone のシミュレータが入っていません。次の1行を実行して（約8GB）、終わったらもう一度実行してください。
DEVELOPER_DIR=\"$DEVELOPER_DIR\" xcodebuild -downloadPlatform iOS"
  phone=$(xcrun simctl create "enigma talk" com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime") || stop "シミュレータを作れませんでした。"
fi

echo "サーバーの4行（smp, xftp, stun, turn）をまとめて貼り付けて、Enter を押してください。"
echo "（貼り付けても画面には出ません）"
servers=
while IFS= read -rs line; do
  servers+=$line$'\n'
  case "$line" in *turn:*) break ;; esac
  [ "${#servers}" -lt 4000 ] || break
done
echo "受け取りました。アプリをダウンロードします…"
curl -fL --progress-bar -o "$work/app.zip" "$url" || stop "ダウンロードできませんでした。"
ditto -x -k "$work/app.zip" "$work"
app="$work/enigma talk.app"
prepare "$app"

echo "シミュレータを起動します（初回は数分かかります）…"
xcrun simctl boot "$phone" 2> /dev/null || true
open -a "$DEVELOPER_DIR/Applications/Simulator.app"
xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl terminate "$phone" "$id" 2> /dev/null || true
xcrun simctl install "$phone" "$app" || stop "アプリを入れられませんでした。"
xcrun simctl spawn "$phone" defaults write "$id" AppleLanguages -array ja > /dev/null 2>&1 || true
xcrun simctl launch "$phone" "$id" > /dev/null || stop "アプリを起動できませんでした。"
echo
echo "✅ シミュレータで enigma talk を開きました。"
