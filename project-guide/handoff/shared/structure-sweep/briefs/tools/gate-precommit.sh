#!/bin/sh
if [ $# -ne 0 ]; then
  echo "usage, from the integration checkout's root with a merge or a Gate fix staged: sh $0" >&2
  exit 2
fi
export PATH=/opt/homebrew/bin:$PATH
OUT="$PWD/artifacts/local/gate-check"
mkdir -p "$OUT"
staged="$(git diff --cached --name-only HEAD)"
[ -n "$staged" ] || { echo "gate-precommit: nothing is staged" >&2; exit 2; }
fail=0
step() {
  name="$1"; shift
  if "$@" > "$OUT/precommit-$name.log" 2>&1; then echo "PASS $name"; else echo "FAIL $name (see $OUT/precommit-$name.log)"; fail=1; fi
}
grown() {
  ! git diff --cached HEAD -- scripts/sketch-lint.baseline.json | grep -qE '^\+ '
}
step sketch-lint npm run -s sketch:lint
step baseline-shrinks-only grown
outside="$(printf '%s\n' "$staged" | grep -v '^sketches/core-loop/' || true)"
if [ -n "$outside" ]; then
  step node-tests node scripts/ci/node-tests.mjs
  step check-docs npm run -s check:docs
  step lint-js npm run -s lint:js
  js="$(printf '%s\n' "$staged" | grep -E '\.(mjs|js)$' || true)"
  if [ -n "$js" ]; then
    step format npx oxfmt -c scripts/ci/oxfmt.json --check $js
  fi
else
  echo "skip node-tests, check-docs, lint-js and format: every staged file is under sketches/core-loop/"
fi
[ "$fail" -eq 0 ] && echo "gate-precommit: PASS" || echo "gate-precommit: FAIL"
exit "$fail"
