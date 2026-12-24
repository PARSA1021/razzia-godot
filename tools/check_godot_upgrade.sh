#!/usr/bin/env bash
# Try the project on another Godot version WITHOUT touching your working copy.
#
#   tools/check_godot_upgrade.sh /path/to/Godot_v4.8-stable_linux.x86_64        (Linux / Git Bash on Windows: the .exe)
#   FAST=1 tools/check_godot_upgrade.sh /path/to/godot                         (the ~2 min tier instead of all ~12 min)
#
# What it does
#   1. makes a throwaway copy of the current commit (git worktree) next to the system temp dir
#   2. lets the new Godot import it (this is where .uid files and new .import keys appear)
#   3. parse-checks every script, then runs tools/run_all_tests.sh with that Godot
#   4. prints what the import changed and where the logs are; your project folder is never modified
# Remove the copy afterwards with:  git worktree remove --force <copy>
# Written for v21 (Godot 4.3 -> 4.8 check); see docs/GODOT_UPGRADE.md.
set -u
NEW="${1:-}"
if [ -z "$NEW" ] || [ ! -x "$NEW" ]; then
  echo "usage: $0 /path/to/new/godot-binary"; exit 2
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$("$NEW" --version 2>/dev/null | head -1)"
COPY="${TMPDIR:-/tmp}/zocari_godot_check_$(echo "$VER" | tr -c 'A-Za-z0-9.' '_')"
OUT="$COPY.logs"
echo "Godot: $VER"
echo "copy:  $COPY"
git -C "$ROOT" worktree remove --force "$COPY" > /dev/null 2>&1
rm -rf "$COPY" "$OUT"
git -C "$ROOT" worktree prune
git -C "$ROOT" worktree add -q --detach "$COPY" HEAD || exit 1
cd "$COPY" || exit 1
echo "== import"
timeout 1200 "$NEW" --headless --path . --import > "$OUT.import.log" 2>&1
echo "  exit $?  (first import may print one 'Failed loading ... Pretendard' line: the project font is read before it is imported)"
echo "== files the import changed"
git status --short | awk '{print $1}' | sort | uniq -c | sed 's/??/new/'
git status --short | grep -v '\.import$' | grep -v '\.uid$' | sed 's/^/  /' | head -20
echo "== parse"
timeout 600 "$NEW" --headless --path . -s tools/parse_all.gd 2>&1 | grep -E "PARSE"
echo "== tests"
GODOT="$NEW" OUT="$OUT" FAST="${FAST:-0}" bash tools/run_all_tests.sh
rc=$?
echo
echo "logs: $OUT    copy: $COPY"
exit $rc
