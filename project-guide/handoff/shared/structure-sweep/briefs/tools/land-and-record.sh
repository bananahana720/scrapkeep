#!/bin/sh
if [ $# -ne 4 ]; then
  echo "usage: sh $0 <merge message file> <records batch .py> <records message file> <records folder>" >&2
  echo "Run from the integration checkout's root with a reviewed merge staged. It commits the merge through" >&2
  echo "gate-commit.sh, pushes it, checks origin/entropy/gate now points at that commit, and only then runs" >&2
  echo "the records batch with the merge's short SHA as its argument in the sibling probe checkout, rewrites" >&2
  echo "the generated page, checks the docs, commits through gate-commit.sh and pushes. Any failure stops it." >&2
  exit 2
fi
set -eu
export PATH=/opt/homebrew/bin:$PATH
tools="$(cd "$(dirname "$0")" && pwd)"
msg="$1"; batch="$2"; rmsg="$3"; records="$(cd "$4" && pwd)"
sh "$tools/gate-commit.sh" "$msg"
git push -q origin HEAD:entropy/gate
git fetch -q origin
merge="$(git rev-parse HEAD)"
[ "$(git rev-parse origin/entropy/gate)" = "$merge" ] || { echo "land-and-record: origin/entropy/gate is not the merge just made" >&2; exit 1; }
short="$(git rev-parse --short=9 HEAD)"
echo "land-and-record: merge landed at $short"
cd "$PWD/../probe"
git fetch -q origin
git checkout -q --detach origin/entropy/gate
[ "$(git rev-parse HEAD)" = "$merge" ] || { echo "land-and-record: probe is not at the merge" >&2; exit 1; }
python3 -I -c "import sys, runpy; sys.path.insert(0, '$records'); sys.argv = ['$(basename "$batch")', '$short']; runpy.run_path('$batch', run_name='__main__')"
node scripts/structure-sweep.mjs --write
npm run -s check:docs > /dev/null
sed "s/{merge}/$short/g" "$rmsg" > "$records/.rmsg-$short.txt"
git add project-guide
sh "$tools/gate-commit.sh" "$records/.rmsg-$short.txt"
git push -q origin HEAD:entropy/gate
echo "land-and-record: records landed at $(git rev-parse --short=9 HEAD)"
