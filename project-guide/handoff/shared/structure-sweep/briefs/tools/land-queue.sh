#!/bin/sh
# usage: sh land-queue.sh   (lands every line of queue.txt in order, one at a time)
# queue.txt line: <unit> <pr> <full head> <batch number> <test> [test ...]
cd "$(dirname "$0")" || exit 2
mkdir queue.lock 2>/dev/null || { echo "land-queue: another runner holds queue.lock" >&2; exit 0; }
trap 'rmdir queue.lock' EXIT
while :; do
  line="$(head -n 1 queue.txt 2>/dev/null)"
  [ -n "$line" ] || { echo "land-queue: queue empty"; exit 0; }
  set -- $line
  echo "land-queue: landing $1"
  if sh land-unit.sh "$@"; then
    tail -n +2 queue.txt > queue.tmp && mv queue.tmp queue.txt
    echo "land-queue: $1 landed"
  else
    echo "land-queue: $1 FAILED; queue stopped with it first" >&2
    exit 1
  fi
done
