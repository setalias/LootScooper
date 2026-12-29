#!/bin/sh
# Checks that the files tools/sync-from-bagsnasty.sh copies are what it would write from the BagsNasty commit
# named in SOURCE. Usage: tools/check-loot.sh
set -eu
cd "$(dirname "$0")/.."
SHA=$(cat SOURCE)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git init -q "$TMP/from"
git -C "$TMP/from" fetch -q --depth 1 https://github.com/setalias/BagsNasty.git "$SHA"
git -C "$TMP/from" checkout -q FETCH_HEAD
tools/sync-from-bagsnasty.sh "$TMP/from" "$TMP/to"
(cd "$TMP/to" && find . -type f) | while read -r f; do
  cmp "$TMP/to/$f" "$f" || echo "$f" >> "$TMP/bad"
done
if [ -f "$TMP/bad" ]; then
  echo "differs from BagsNasty $SHA: run tools/sync-from-bagsnasty.sh" >&2
  exit 1
fi
echo "check-loot: the loot key matches BagsNasty $SHA"
