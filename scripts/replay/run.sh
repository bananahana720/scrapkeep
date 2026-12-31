#!/usr/bin/env bash
# Puts one old fault back in a checkout of its own and runs what a pull request runs. Usage: run.sh <fault> [out dir]
# Needs GODOT_BIN and an absolute save folder (XDG_DATA_HOME on Linux, HOME on a Mac). The checkout must be clean and imported.
set -uo pipefail
fault=$1; out=${2:-artifacts/local/replay}; mkdir -p "$out"; out=$(cd "$out" && pwd)
cd "$(git rev-parse --show-toplevel)"
start=$(git rev-parse HEAD)
git apply -R --whitespace=nowarn "scripts/replay/$fault.patch" || { echo "RESULT $fault does not apply"; exit 1; }
git add sketches
git -c core.hooksPath=/dev/null -c user.name=replay -c user.email=replay@example.invalid commit -qm "old fault $fault back"
node scripts/sketch-lint.mjs --sketch core-loop --skip-model-check > "$out/$fault.lint.txt" 2>&1 && lint=green || lint=RED
node scripts/sketch-fast.mjs --base "$start" --budget 450 --width 4 --ci-godot-only > "$out/$fault.tests.txt" 2>&1 && tests=green || tests=RED
{ echo "RESULT $fault lint $lint tests $tests"; grep -E "^(FAIL|NO VERDICT)|pr-red|base-red|new failing|^sketch:fast" "$out/$fault.tests.txt" | cut -c1-400; } | tee "$out/$fault.result.txt"
git switch -q --detach "$start"
