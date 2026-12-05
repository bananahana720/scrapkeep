# Scope of unit G60, round 63

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G60: check:agents reports a missing .claude/settings.json instead of passing (LEAD-389)

**Why.** Confirmed on a scratch copy of fa8e6dcb1. With `.claude/settings.json` present, `node scripts/check-agents.mjs --root <copy>` prints "check:agents pass: 0 findings". After moving the file away it prints the same line and exits 0. So deleting the file drops the pstack registration and all ten deny rules G58 pinned, and nothing notices.

Why the early return exists: `git log -S'if (!(await exists(abs))) return;' fa8e6dcb1 -- scripts/check-agents.mjs` prints one commit, ae22a4318 ("correct(tooling): ... enforce in check:agents", 26 Nov). That commit added `checkClaudeSettings`, its early return and the test at the same time. The only thing that depends on the early return is the test fixture: `buildCleanRepo` in tests/check-agents.test.js never writes `.claude/settings.json`. Two tests need that fixture to exit 0: "clean Antigravity repo fixture passes check-agents with 0 findings" (line 65, which also asserts 0 findings) and "checks .codex/agents/*.toml ..." (line 304, passRun at line 395). That is why the settings test is named "...when .claude/settings.json exists".

No real caller runs without the file:
- `git ls-tree fa8e6dcb1 .claude/` lists `.claude/settings.json` as tracked, and .gitignore ignores only `.claude/worktrees/`.
- `git grep -n -P 'check-agents|check:agents' fa8e6dcb1 -- ':!*.md'` finds these callers, all of which check out the full repo:
  - package.json:30 (`npm run check:agents`)
  - .github/workflows/ci.yml:134, in the lint job. Its sparse-checkout starts with `/*` and excludes only sketch asset folders.
  - scripts/check-docs.mjs `checkAgentsStage` (line 259). It runs with `--root docs.root` only when `.agents` exists there. The docs CI job also checks out `/*`, and tests/check-docs.test.js and its fixtures (tests/fixtures/check-docs) create no `.agents` folder, so that stage never runs on a fixture.
  - .agents/skills/scrapkeep-gemini-workflows/scripts/pr_gate_review.py:66 (`npm run check:agents` in a full checkout)
  - scripts/ci/affected.mjs, which picks the job to run and does not run the check itself
- tests/check-scope.test.js only classifies paths.
- tools/cloud/CLOUD-SETUP.md:17 says the settings "travel with the repo", so cloud, Antigravity and Codex sessions all have the file.

No exception is needed.

Trial on the scratch copy: I made the base change and moved the fixture. The new test fails on the base code (1 failure, "enforces pstack@cursor-plugins registration and every deny rule") and passes with the change (10 of 10). The change alone, without the fixture move, breaks exactly the two clean-fixture tests named above.

**Files it would change.**
- scripts/check-agents.mjs
- tests/check-agents.test.js

**Searches it ran.**
- git -C <probe> grep -n -P 'settings\.json|checkClaudeSettings' fa8e6dcb1 -- scripts/check-agents.mjs tests/check-agents.test.js -> 6 hits: check-agents.mjs:567,568,676; test:248,265,288
- git -C <probe> log --oneline -S'if (!(await exists(abs))) return;' fa8e6dcb1 -- scripts/check-agents.mjs -> 1 commit, ae22a4318 (the commit that added checkClaudeSettings, the guard and the test together)
- git -C <probe> grep -n -P '^test\(' fa8e6dcb1 -- tests/check-agents.test.js -> 10 tests; grep 'status, 0' -> 3 hits (lines 70, 298, 395); the tests at 65 and 304 rely on a fixture with no settings file
- git -C <probe> grep -n -P 'check-agents|check:agents' fa8e6dcb1 -- ':!*.md' -> callers: package.json:30, .github/workflows/ci.yml:134, scripts/check-docs.mjs:260 (checkAgentsStage), pr_gate_review.py:66, scripts/ci/affected.mjs:22, affected.test.mjs, node-tests.mjs:115 (a shard weight, not a budget)
- git -C <probe> grep -n -P 'sparse-checkout|--root' fa8e6dcb1 -- .github scripts/ci scripts/hooks scripts/check-docs.mjs scripts/sketch-fast.mjs .agents/skills -> 5 sparse checkouts in ci.yml; the lint (line 90) and docs (line 154) jobs both start with '/*', so .claude/settings.json is present
- git -C <probe> grep -n -P '\.claude/settings\.json' fa8e6dcb1 -- ':!project-guide/handoff/shared/structure-sweep' ':!artifacts' -> 15 hits; no script writes, moves or deletes the file; CLOUD-SETUP.md:17 says it travels with the repo
- git -C <probe> ls-tree fa8e6dcb1 .claude/ -> settings.json is tracked; .gitignore:19 ignores only .claude/worktrees/
- git -C <probe> grep -l -P 'check-docs\.mjs|checkAgentsStage' fa8e6dcb1 -- '*.js' '*.mjs' '*.cjs' -> check-docs.mjs, pre-push.mjs, sketch-fast.mjs, tests/check-docs.test.js, tests/check-scope.test.js; neither test builds an .agents fixture (tests/fixtures/check-docs has no .agents or .claude path)
- scratch run (git archive of scripts, tests/check-agents.test.js, .agents, .claude, .codex): `node --test tests/check-agents.test.js` -> 10/10 pass on base; check-agents with the settings file removed -> 'pass: 0 findings', exit 0

**Parts.**
- **scripts/check-agents.mjs checkClaudeSettings (line 570).** Replace `if (!(await exists(abs))) return;` with a block that calls `findings.fail("settings", rel, 0, "missing: it registers pstack and holds the pinned permissions.deny rules")` and then returns. Keep the `exists` guard rather than dropping it: without the guard, readNormalized's ENOENT would land in the catch and report a misleading "invalid JSON: ENOENT ...". The message must not restate a value and needs no new code comment. Nothing else in the file changes.
- **tests/check-agents.test.js fixture.** Hoist the `DENY` array from inside the settings test (lines 249-260) to module scope. Add a module-level `VALID_SETTINGS` object, the same object the settings test's passing write uses: extraKnownMarketplaces cursor-plugins, enabledPlugins pstack@cursor-plugins: true, permissions.deny: DENY. Have `buildCleanRepo` write it to `.claude/settings.json`; the folder `.claude/agents` is already created there. The clean-fixture test (line 65, 0 findings) and the codex test (line 395, status 0) then still pass unchanged. In the settings test, replace the inline passing settings object with `VALID_SETTINGS` so the shape lives in one place.
- **tests/check-agents.test.js settings test (line 248).** Rename it to drop " when .claude/settings.json exists". As its first step, `rm` the fixture's `.claude/settings.json`, run the check, and assert status 1 plus a finding with check === "settings", file === ".claude/settings.json" and a message that starts with "missing". Then carry on with the existing fail and pass steps unchanged. No existing assertion is removed or loosened. This step fails on the base code; I checked on the scratch copy.

**Left, with reasons.**
- CONTRIBUTING.md line 38 (the check:agents row): it already lists `.claude/settings.json` pstack registration and the ten pinned deny rules. A missing file failing is implied, and adding words would restate the check.
- scripts/check-docs.mjs checkAgentsStage: its `.agents` guard keeps the stage off fixture roots. Nothing there needs to change.
- scripts/ci/node-tests.mjs:115 weight for check-agents.test.js (1_300): it is a shard weight, not a time budget, and one extra spawn (about 100 ms) does not call for re-pinning it.
- The other early returns in check-agents.mjs (checkPythonWorkflows when `.agents/skills` is missing, and the `continue` on lines 468 and 520): they are outside this lead. Their folders are optional by design, so leave them.

**Done looks like.** On a checkout with `.claude/settings.json` removed, `npm run check:agents` exits 1 and prints `FAILURE settings .claude/settings.json:0 missing: ...`. With the tracked file it still passes with 0 findings. In tests/check-agents.test.js the renamed settings test asserts the missing-file finding, and that assertion fails on fa8e6dcb1's check-agents.mjs. `buildCleanRepo` writes a valid settings file, so the clean-fixture and codex tests still pass with their assertions untouched. Only scripts/check-agents.mjs and tests/check-agents.test.js change, and no comments are added.

**Focused tests.**
- node --test tests/check-agents.test.js
- npm run check:agents
- npm run check:docs (runs check-agents as a stage on the real tree)
- node scripts/ci/node-tests.mjs --shuffle (or the shard holding check-agents.test.js) to confirm the cleanup in the finally blocks still holds
- npm run sketch:fast -- --base <stage> per AGENTS.md rule 4 (no Godot file changes, so its pick should be small)

**Risks.**
- A checkout that leaves `.claude/` out of a sparse pattern would now fail check:agents. None exists today: both CI jobs that run it check out `/*`. Any future sparse job would need to keep `.claude/settings.json`.
- Running check-agents with `--root` on a hand-made folder that has no settings file now reports one finding. The only such use is the test fixture, which this unit updates.
- The format:changed check in CI runs prettier on the test file, so the writer should format the hoisted `DENY` and `VALID_SETTINGS` blocks to prettier style.

**Not settled.**
- The exact wording of the finding message is the writer's call within the no-slop rule. The test should match only `startsWith("missing")` plus check and file, so the wording stays free.
- File-level overlap: none. G60 owns only scripts/check-agents.mjs and tests/check-agents.test.js. T37, T38 and T39 own top-level GDScript tests (tests/d*, f*/g*, h*/j*/k* .gd), C30 owns a GDScript test of rogue ids, and G59 owns tools/test_batch_driver.gd and its test. In flight: D17, T35 (tests/e*.gd, i*.gd), B14 and T36. None touches these two files, and G58 has landed. No ordering constraint applies, so G60 can land in any order.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Risk 3 says the CI format:changed check runs prettier. It runs oxfmt: scripts/ci/format-changed.mjs:65-69 calls `oxfmt -c scripts/ci/oxfmt.json`, and the package.json `format` script uses oxfmt too. The writer formats with oxfmt (`node scripts/ci/format-changed.mjs --base origin/entropy/gate`), not prettier.
- Minor: scripts/ci/node-tests.mjs has two weight rows for this file, line 114 (`tests/check-agents.test.js`) and line 115 (`check-agents.test.js`), not just line 115. Both are shard weights, and leaving them alone is still right.
- Minor: the planned assertion `message.startsWith("missing")` does not single out the new finding. Two existing settings messages also start with "missing" (`missing enabledPlugins[...]` and `missing extraKnownMarketplaces[...]`). It still fails on the base, where a missing file gives no findings at all, but it does not tell the new finding apart from a fallback that parses `{}` and emits all twelve findings.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the scope's plan. One alternative leaves no less code: treat a missing file as `parsed = {}` so that the existing checks fire. That emits twelve findings (pstack, marketplace and ten deny lines) where one would do, so a single `missing` finding behind the kept `exists` guard is better. One change to the test: after removing the fixture's settings file, assert `findings.length === 1` and that this one finding has check \"settings\" and file \".claude/settings.json\", instead of only `startsWith(\"missing\")`. The clean-fixture test already asserts 0 findings with the file present, so exactly one finding without the file is the tight check. I tried this on a scratch copy of fa8e6dcb1, with the guard changed to `findings.fail(\"settings\", rel, 0, \"missing\"); return;`, buildCleanRepo writing a valid settings file, and a probe test that removes the file and asserts status 1, exactly one finding and that finding's file: 11 of 11 pass. Without the fixture change, the code change alone fails exactly the two status-0 tests (\"clean Antigravity repo fixture...\" and \"checks .codex/agents/*.toml...\"), which matches the scope. Every other buildCleanRepo test asserts status 1 plus specific `some(...)` findings, so an extra finding could not break them in any case.

**What the brief must carry.**
- This unit is a deliberate behaviour change to a tooling check that LEAD-389 admits, not a structure-only refactor under hard limit 1. Say so in the brief and in the PR text, and state that no existing assertion is removed or loosened (the fail and pass steps of the settings test stay as they are).
- In the new test step, assert exactly one finding (`findings.length === 1`) with check "settings" and file ".claude/settings.json", and status 1. A bare `startsWith("missing")` also matches the existing `missing enabledPlugins` and `missing extraKnownMarketplaces` messages.
- Format with oxfmt through `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, not prettier. Also run `npm run lint:js`, since scripts/ changes.
- Keep the `exists` guard and turn its bare return into a finding followed by a return. Dropping the guard would send ENOENT into the catch and report a misleading `invalid JSON: ENOENT ...`.
- Callers re-checked, with none missed. package.json:30 and .github/workflows/ci.yml:134 (the lint job checks out `/*`). check-docs.mjs checkAgentsStage (lines 259-298) runs only where `.agents` exists. No check-docs test fixture creates `.agents` or `.claude` (tests/fixtures/check-docs has none, and runCustomRepo calls pass no `.agents` paths). The pre-push hook (pre-push.mjs:404) and sketch-fast.mjs:1870 run check-docs on the real checkout. worktree-sandbox makes full worktrees. pr_gate_review.py:66 runs in a full checkout. scripts/ci/affected.mjs:20 already routes a `.claude/` change, a delete included, to both the lint and docs jobs (affected.test.mjs:84-97). Nothing pins the old test title anywhere in the tree (`git grep -F 'every deny rule when'` finds only the test itself), and scripts/ci/dated-records.json does not list either file.
- Files: only scripts/check-agents.mjs (checkClaudeSettings, line 570) and tests/check-agents.test.js (buildCleanRepo, the settings test at line 248, plus a module-scope DENY and VALID_SETTINGS). None of the other candidates (T37, T38, T39, C30, G59) or the in-flight units (D17, T35, B14, T36) owns either file, so it can land in any order. check-agents scans tools/ for retired tokens, but G59's edit to tools/test_batch_driver.gd does not touch the fixture or the settings check.
