#!/bin/bash
# Fetches the simplex-chat commit named in upstream.txt into the given folder and applies the enigma talk overlay.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
commit=$(sed -n 's/^commit=//p' "$here/upstream.txt")
[[ $commit =~ ^[0-9a-f]{40}$ ]] || { echo "error: upstream.txt has no commit" >&2; exit 1; }
mkdir -p "$1" && cd "$1"
git init -q
git fetch -q --depth 1 https://github.com/simplex-chat/simplex-chat.git "$commit"
git checkout -q FETCH_HEAD
python3 "$here/overlay/apply.py" .
