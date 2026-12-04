#!/bin/sh
# Start the review of one unit: read its pushed head, check it merges onto the integration tip, write
# the review brief with make-review.py, commit and push it on entropy/briefs, and print the args
# review-panel.js takes. Run from the root of the briefs checkout:
#
#     sh <this file> <unit> <pull request> <unit branch> <writer brief file name> <gate notes file>
#
# The probe checkout beside this one must exist (../probe); nothing there is changed but HEAD.
set -eu
[ "$#" -eq 5 ] || { echo "usage: start-review.sh <unit> <pr> <branch> <writer brief, e.g. r59-d14.md> <gate notes .md>" >&2; exit 2; }
unit="$1"; pr="$2"; branch="$3"; brief="$4"; notes="$(cd "$(dirname "$5")" && pwd)/$(basename "$5")"
export PATH=/opt/homebrew/bin:$PATH
tools="project-guide/handoff/shared/structure-sweep/briefs/tools"
dir="project-guide/handoff/shared/structure-sweep/briefs"
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "start-review: the briefs checkout has uncommitted changes" >&2; exit 1; }
git fetch -q origin
head="$(git rev-parse "origin/$branch")"
gate="$(git rev-parse origin/entropy/gate)"
base="$(git merge-base "$head" "$gate")"
git merge-tree --write-tree "$gate" "$head" >/dev/null || { echo "start-review: $branch does not merge cleanly onto entropy/gate" >&2; exit 1; }
echo "start-review: $unit head $head, merge-base $base, gate $gate, merges cleanly"
git diff --stat "$base" "$head" | tail -1
node "$tools/added-comments.mjs" "$gate" "$head" | tail -3
git merge -q --no-edit origin/entropy/gate
out="$(python3 -I "$tools/make-review.py" "$unit" "$pr" "$branch" "$head" "$base" "$gate" "$PWD/$dir/$brief" "$notes")"
echo "$out"
file="$(printf '%s\n' "$out" | awk '{print $1}' | grep '^review-' | tail -1)"
[ -n "$file" ] || { echo "start-review: make-review.py named no review file" >&2; exit 1; }
git add "$dir"
git commit -q -m "Review brief for $unit

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git push -q origin HEAD:entropy/briefs
printf '{"unit":"%s","pr":%s,"briefsSha":"%s","briefFile":"%s","head":"%s","base":"%s","gate":"%s"}\n' "$unit" "$pr" "$(git rev-parse HEAD)" "$file" "$head" "$base" "$gate"
