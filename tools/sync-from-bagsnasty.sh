#!/bin/sh
# The loot key is one piece of code with two homes: built into BagsNasty, and this addon. BagsNasty has the
# master copy. This copies it here: Keys.lua, Loot*.lua, their pictures and sounds, the mock client and the loot
# key's tests, with the names of frames and saved settings changed. Commit and push BagsNasty first: its commit
# goes into SOURCE, and tools/check-loot.sh compares the two in CI. Never edit those files here.
# Usage: tools/sync-from-bagsnasty.sh [../bagsnasty] [folder to write to, for check-loot.sh]
set -eu
cd "$(dirname "$0")/.."
FROM=${1:-../bagsnasty}
TO=${2:-.}
if [ "$TO" = . ] && [ -n "$(git -C "$FROM" status --porcelain -- 'Loot*.lua' Keys.lua media tests)" ]; then
  echo "commit BagsNasty first: SOURCE must name a commit" >&2
  exit 1
fi
mkdir -p "$TO/media/fonts" "$TO/tests"
for f in "$FROM"/Loot*.lua "$FROM"/Keys.lua; do
  sed -E 's/BagsNasty(Loot|Look|Free)/LootScooper\1/g' "$f" > "$TO/$(basename "$f")"
done
cp "$FROM"/media/loot-* "$TO/media/"
cp "$FROM"/media/fonts/* "$TO/media/fonts/"
sed 's/BagsNasty/LootScooper/g' "$FROM/tests/mock.lua" > "$TO/tests/mock.lua"
{
  echo "-- The loot key's tests, copied from BagsNasty by tools/sync-from-bagsnasty.sh. Run by tests/run.lua."
  sed -n '/^-- -* loot key$/,/^test("\/bn opens the settings/p' "$FROM/tests/run.lua" | sed '$d' \
    | sed -e 's/BagsNasty/LootScooper/g' -e 's/BAGSNASTY/LOOTSCOOPER/g'
} > "$TO/tests/loot.lua"
git -C "$FROM" rev-parse HEAD > "$TO/SOURCE"
