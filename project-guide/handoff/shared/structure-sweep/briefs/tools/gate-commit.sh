#!/bin/sh
# usage, from the gate checkout's root with the merge staged: sh gate-commit.sh <file holding the commit message>
[ -f "$1" ] || { echo "gate-commit: pass a file holding the commit message" >&2; exit 2; }
here=$(dirname "$0")
log="$PWD/artifacts/local/gate-check/gate-commit.log"
mkdir -p "$(dirname "$log")"
if sh "$here/gate-precommit.sh" > "$log" 2>&1; then
  tail -3 "$log"
  git commit -q -F "$1" && git log --oneline -1
else
  tail -6 "$log"
  echo "gate-commit: pre-commit checks failed; nothing committed" >&2
  exit 1
fi
