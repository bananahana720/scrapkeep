#!/bin/sh
# usage: sh land-unit.sh <unit> <pr> <full head> <batch number> [tests/a.gd ...]
# merges the PR on a fresh gate checkout, runs the focused tests and sketch:lint, then lands the merge and its records
[ $# -ge 4 ] || { echo "usage: sh land-unit.sh <unit> <pr> <full head> <batch number> [tests/a.gd ...]" >&2; exit 2; }
u=$1; pr=$2; head=$3; n=$4; shift 4
lu=$(echo "$u" | tr 'A-Z' 'a-z')
R=/Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/records
T=/Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/briefs/project-guide/handoff/shared/structure-sweep/briefs/tools
export PATH=/opt/homebrew/bin:$PATH
[ -f "$R/batch$n.py" ] && [ -f "$R/msg-$lu.txt" ] && [ -f "$R/msg-r$n.txt" ] || { echo "land-unit: write batch$n.py, msg-$lu.txt and msg-r$n.txt first (make-batch.py)" >&2; exit 2; }
cd /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/gate || exit 2
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "land-unit: the gate checkout has changes" >&2; exit 2; }
branch=$(gh pr view "$pr" --json headRefName -q .headRefName) || exit 2
git fetch -q origin && git checkout -q --detach origin/entropy/gate || exit 2
sh "$T/merge-unit.sh" "$pr" "$branch" "$head" || exit 1
if [ $# -gt 0 ]; then
  sh "$R/run-focused.sh" "$lu" "$@"
  grep -q '^named exit 0$' "$R/run-$lu.log" && grep -q '^lint exit 0$' "$R/run-$lu.log" || { echo "land-unit: focused tests or lint failed; see $R/run-$lu.log; the merge is staged, not landed" >&2; exit 1; }
  grep -E ' (PASS|FAIL)' "$R/run-$lu.log"
fi
sh "$T/land-and-record.sh" "$R/msg-$lu.txt" "$R/batch$n.py" "$R/msg-r$n.txt" "$R" > "$R/land-$lu.log" 2>&1
s=$?
grep -E 'landed at|FAIL' "$R/land-$lu.log"
exit $s
