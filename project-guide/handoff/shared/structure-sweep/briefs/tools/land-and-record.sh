#!/bin/sh
if [ $# -ne 4 ] && ! { [ $# -eq 5 ] && [ "$1" = "--records-only" ]; }; then
  echo "usage: sh $0 <merge message file> <records batch .py> <records message file> <records folder>" >&2
  echo "   or: sh $0 --records-only <merge SHA already on origin/entropy/gate> <records batch .py> <records message file> <records folder>" >&2
  echo "Run from the integration checkout's root with a reviewed merge staged. It commits the merge through" >&2
  echo "gate-commit.sh, pushes it, checks origin/entropy/gate now points at that commit, and only then runs" >&2
  echo "the records batch with the merge's short SHA as its argument in the sibling probe checkout, rewrites" >&2
  echo "the generated page, checks the docs, commits through gate-commit.sh and pushes. Any failure stops it." >&2
  exit 2
fi
set -eu
export PATH=/opt/homebrew/bin:$PATH
tools="$(cd "$(dirname "$0")" && pwd)"
remote_is() {
  for try in 1 2 3 4 5 6; do
    [ "$(git ls-remote origin refs/heads/entropy/gate | cut -f1)" = "$1" ] && return 0
    sleep 5
  done
  return 1
}
if [ "$1" = "--records-only" ]; then
  merge="$(git rev-parse "$2^{commit}")"; batch="$3"; rmsg="$4"; records="$(cd "$5" && pwd)"
else
  msg="$1"; batch="$2"; rmsg="$3"; records="$(cd "$4" && pwd)"
  sh "$tools/gate-commit.sh" "$msg"
  git push -q origin HEAD:entropy/gate
  merge="$(git rev-parse HEAD)"
fi
remote_is "$merge" || { echo "land-and-record: origin's entropy/gate is not $merge after 30 s" >&2; exit 1; }
short="$(git rev-parse --short=9 "$merge")"
echo "land-and-record: merge landed at $short"
cd "$PWD/../probe"
git fetch -q origin
git checkout -q --detach "$merge"
trap 'status=$?; if [ "$status" -ne 0 ]; then git restore --staged --worktree project-guide; echo "land-and-record: records step failed; the probe checkout is back at $short with no record change, so fix the batch and rerun with --records-only $short" >&2; fi' EXIT
python3 -I -c "import sys, runpy; sys.path.insert(0, '$records'); sys.argv = ['$(basename "$batch")', '$short']; runpy.run_path('$batch', run_name='__main__')"
node scripts/structure-sweep.mjs --write
npm run -s check:docs > /dev/null
sed "s/{merge}/$short/g" "$rmsg" > "$records/.rmsg-$short.txt"
git add project-guide
sh "$tools/gate-commit.sh" "$records/.rmsg-$short.txt"
git push -q origin HEAD:entropy/gate
remote_is "$(git rev-parse HEAD)" || { echo "land-and-record: the records commit is not on origin's entropy/gate after 30 s" >&2; exit 1; }
echo "land-and-record: records landed at $(git rev-parse --short=9 HEAD)"
