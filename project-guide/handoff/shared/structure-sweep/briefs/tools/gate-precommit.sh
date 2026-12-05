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
  node -e '
const { execFileSync } = require("node:child_process");
const read = (spec) => { try { return JSON.parse(execFileSync("git", ["show", spec], { encoding: "utf8" })); } catch { return {}; } };
const before = read("HEAD:scripts/sketch-lint.baseline.json");
const after = read(":scripts/sketch-lint.baseline.json");
const entries = (v) => (Array.isArray(v) ? v : v && typeof v === "object" ? Object.keys(v) : [v]).map(String);
const renames = execFileSync("git", ["diff", "--cached", "-M", "--name-status", "HEAD"], { encoding: "utf8" })
  .split("\n").map((l) => l.split("\t")).filter((c) => /^R/.test(c[0] || "")).map((c) => [c[1], c[2]]);
const added = [];
for (const [rule, list] of Object.entries(after)) {
  if (!Object.hasOwn(before, rule)) continue;
  const had = new Set(entries(before[rule]));
  const kept = new Set(entries(list));
  for (const e of entries(list)) {
    if (had.has(e)) continue;
    const moved = renames.some(([from, to]) => e.includes(to) && had.has(e.split(to).join(from)) && !kept.has(e.split(to).join(from)));
    if (!moved) added.push(rule + " " + e);
  }
}
if (added.length) { console.log("baseline gains:\n" + added.join("\n")); process.exit(1); }
'
}
step sketch-lint npm run -s sketch:lint
step baseline-shrinks-only grown
outside="$(printf '%s\n' "$staged" | grep -v '^sketches/core-loop/' || true)"
pages_only="$(printf '%s\n' "$staged" | grep -v -E '^project-guide/.*\.(md|tsv)$' || true)"
if [ -z "$pages_only" ]; then
  step check-docs npm run -s check:docs
  echo "skip node-tests, lint-js and format: every staged file is a project-guide page"
elif [ -n "$outside" ]; then
  step node-tests timeout 900 node scripts/ci/node-tests.mjs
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
