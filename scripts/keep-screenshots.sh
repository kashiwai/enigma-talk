#!/bin/bash
# Replaces the branch "screenshots" with the pictures of this run. Only PNG files: never the app, which holds the server passwords.
# Usage: scripts/keep-screenshots.sh <output dir>
set -euo pipefail
shopt -s nullglob
files=("$1"/*.png)
[ "${#files[@]}" -gt 0 ] || { echo "no screenshots"; exit 0; }
dir=$(mktemp -d)
for f in "${files[@]}"; do sips -Z 1000 "$f" --out "$dir/$(basename "$f")" > /dev/null; done
export GIT_INDEX_FILE=$dir/index
git --work-tree="$dir" add -f -- "$dir"/*.png
commit=$(git -c user.name="enigma talk" -c user.email="noreply@users.noreply.github.com" commit-tree "$(git write-tree)" -m "Screenshots of run ${GITHUB_RUN_ID:-local}")
git push -f origin "$commit:refs/heads/screenshots"
