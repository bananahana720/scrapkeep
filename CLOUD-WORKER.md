# Working in a cloud session

You work alone in a cloud VM on this repository (Godot 4.7.2 game in `sketches/core-loop`). Read `AGENTS.md` first and follow it. Do the work yourself and finish it without asking: nobody watches this session. Decide small questions and name them in the report.

## Set up

- Fetch origin (can take minutes). Start your branch from the commit your job names, else from `origin/t3/trunk`. If your job names an existing branch, continue on it.
- The session hook installs Godot at `/opt/scrapkeep-toolchain/Godot_v4.7.2-stable_linux.x86_64` (`GODOT_BIN`). If it did not: `SCRAPKEEP_SETUP_STRICT=1 bash tools/cloud/setup.sh`.
- Import once: `node scripts/import-stamp.mjs import`.
- Give every engine start its own absolute `XDG_DATA_HOME` inside `artifacts/local`.

## Tests

- One test: `$GODOT_BIN --headless --audio-driver Dummy [--fixed-fps N] --path sketches/core-loop -s res://tests/NAME_test.gd`. Use `--fixed-fps N` if the first five lines of the test ask for it, else its result is wrong.
- Green means exit 0 and no `SCRIPT ERROR` line. A test may declare `script-errors=N` in its first five lines.
- `Can't open dynamic library ... horde_stepper` means the fast native library did not load on this Linux and the slower script path ran. Say so in the report when a test about crowds is part of your proof.
- Before you hand over: `npm run -s sketch:lint`, `npm run -s sketch:load -- --base origin/t3/trunk`, and the tests of everything you touched.
- The VM has no graphics card and no music files. No pictures, no frame times, no judgement of sound. Say what somebody with a screen still has to look at.
- Run up to four things at once. No long sleeps.

## Rules

- Push only to your own branch, after every finished step: the machine can be lost. Never force, no pull request, no other branch.
- This repository is public. No personal names, emails, plans or story explanations in files, commits or messages.
- Never weaken, skip or narrow a test to get a pass. Prove a new check with a planted fault.
- Commits end with the co-author line of your model.
- End the turn only when the work is finished or truly blocked.

## Report

Your last message, and the same text as `artifacts/cloud-report.md` in the last commit (`git add -f`), under 300 words, plain language: what changed for a player or a builder, the commit, each test with its result line, what is not proven, what is open. Whoever joins the work removes the file.
