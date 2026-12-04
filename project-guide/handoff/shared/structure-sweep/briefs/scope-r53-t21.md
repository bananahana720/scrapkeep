# Scope of unit T21, round 53

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T21: gitAsync kill test holds under load (LEAD-309) and a test pins display-run's water_flow_stills entry (LEAD-227)

**Why.** Both leads are real and I reproduced both in a scratch copy of d769d034f. LEAD-309: the trap stand-in is a fresh /bin/sh. If gitAsync's 300 ms limit fires before that shell has run `trap "" TERM`, the SIGTERM arrives while TERM still has its default action, so the shell dies of SIGTERM where the test expects SIGKILL. The same race gives a second symptom in case 1: the shell dies before the fakeGit preamble's `echo $$ > pid` and readFileSync(pid) throws ENOENT. Nothing else races. runProcess sends SIGTERM only to the direct child (reapGroup false), the 'close' signal is the real death signal, and libuv resets signal dispositions in the child, so the parent cannot pre-ignore TERM. Scratch evidence: under `taskpolicy -c utility` with 24 parallel copies, 18 CPU burners and 8 fork loops, the unchanged test failed 28/48 (12 SIGTERM-not-SIGKILL, 16 no-pid-file) and 31/48 on a second run. The fixed test passed 48/48 under the same load. Under the harsher `taskpolicy -c background` load the unchanged test failed 48/48 and the fixed test passed 48/48. Without the QoS wrapper (48 parallel copies, 54 burners, 18 fork loops) the unchanged test passed 144/144, and alone it passes. LEAD-227: watchedTools (scripts/gate/display-run.mjs:164-185) maps res://tools/water_flow_stills.gd to sha256 pins for tools/water_flow_stills.gd (ad2227…8ae3) and tools/offscreen_window.gd (ff202f…465d). It maps res://tools/offscreen_probe.gd to pins for offscreen_probe.gd (0092a9…b1), dam_look_capture.gd (e05fe9…40) and offscreen_window.gd. All five pins match the tip's files (I hashed them with shasum -a 256 on git show output). hasWatchedVersion() hashes the live files under cwd. Only the probe chain is held, because capture() in display-run.test.mjs copies the three live probe-chain files into a scratch tree and the tests expect runs to start. I changed the water_flow_stills pin's last hex digit in the unchanged scratch copy and all 10 display-run tests still passed. With the proposed change, a wrong water pin, a wrong water key or an edited water_flow_stills.gd each fail exactly one test, and the unchanged pins pass 10/10. On the doc side, no live page names the tool's flags. picture-proof.md:94-96 names only the tool and says how a tool qualifies, and the flags (--out, --shader, --calm) live in scripts/water-flow-stills.mjs toolArgs and in water_flow_stills.gd _initialize, which agree. So that part of the lead needs nothing.

**Files it would change.**
- scripts/lib/git.test.mjs
- scripts/gate/display-run.test.mjs

**Searches it ran.**
- git show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-(309|227)\t' -> 2 rows, both kind T, risk low, open
- git show ${TIP}:scripts/lib/git.mjs | grep -n -P 'gitAsync|SIGTERM|SIGKILL|grace|kill' -> gitAsync at 62, runProcess with killGraceMs: graceMs and reapGroup: false (68-69), GIT_STOP_GRACE_MS = 5000
- git show ${TIP}:scripts/lib/proc.mjs lines 93-282 (runProcess): the timeout timer calls terminate(false), which sends SIGTERM via child.kill and then an unref'd killTimer sends SIGKILL after killGraceMs; the result comes from the 'close' (code, sig) event
- git show ${TIP}:scripts/lib/git.test.mjs lines 196-277: fakeGit writes `echo $$ > pid` before the body; the kill test is at 245-277 with [limit, grace, early] = [300, 1500, 50]
- git show ${TIP}:scripts/gate/display-run.mjs | grep -n -P 'watchedTools|water_flow|probe|sha|pin|hash' -> watchedTools 164-185, hasWatchedVersion 187-196, the macCapture refusal at 269
- git show ${TIP}:scripts/gate/display-run.test.mjs | grep -n -P 'test\(|offscreen_probe|water_flow|...' -> 10 tests; capture() copies only offscreen_probe.gd, dam_look_capture.gd and offscreen_window.gd (line 27); 0 hits for water_flow
- git grep -n -P 'water_flow_stills|water-flow-stills' ${TIP} -- . -> 7 files: display-run.mjs, water-flow-stills.mjs, tools/water_flow_stills.gd, picture-proof.md:94, artifacts/proof/w44-water-flows/capture.json, plus pool.tsv and structure-sweep/scripts.md
- git grep -n -P -- '--calm\b|water-flow-stills|SCRAPKEEP_WATER_FLOW_PLANT' ${TIP} -- . -> no doc page names the flags; only water-flow-stills.mjs:15-31, water_flow_stills.gd:24,35 and tests/water_flow_test.gd:15,34
- git show ${TIP}:scripts/ci/dated-records.json | grep -n -P 'picture-proof|scrapkeep-verify' -> 0 hits
- git grep -n -P 'display-run|water-flow|git\.test' ${TIP} -- scripts/ci scripts/lib/test-groups.mjs scripts/hooks .github -> 0 hits (no CI selection pins these tests)
- git grep -c -P 'git\.test|display-run' ${TIP} -- scripts/sketch-lint.baseline.json scripts/sketch-lint.mjs -> 0
- grep of the 8 in-flight briefs (r46-c15, r50-b12, r51-w12, r51-t19, r52-k6, r52-b13, r52-g39, r52-t20) for git.test.mjs, display-run, proc.mjs or water flow -> none owns either file; each mentions scripts/lib/git.mjs only in the shared rule 9 text

**Parts.**
- **LEAD-309: kill test waits on the stand-in's readiness, not a fixed 300 ms (scripts/lib/git.test.mjs, test 'gitAsync stops a call that passes its limit with SIGTERM, and kills it after the grace only when it stays').** Both stand-in bodies write a marker after their setup and just before the exec: case 1 becomes `: > ready\nexec /bin/sleep 30` and case 2 becomes `trap "" TERM\n: > ready\nexec /bin/sleep 30` (gitAsync runs with cwd: bin, so this writes bin/ready). Keep [grace, early] = [1500, 50]. Make limit a loop variable starting at 300: call gitAsync, record error and ms, and stop retrying once existsSync(path.join(bin, 'ready')) is true; otherwise multiply limit by 4, up to 4800 (so 300, then 1200, then 4800). After the loop, assert the marker exists with the message 'the stand-in never reached its sleep before the limit'. Then keep every existing assertion: error.signal equals the expected signal, the message regex is built from the actual limit, the case-2 lower bound is ms >= limit + grace - early, and the pid file plus processLive(pid) === false. Case 1's upper bound becomes ms < limit + grace, meaning the caller returned before the kill timer would have fired. The old fixed ms < grace cannot hold once the limit has grown. The marker is written only when case 2's TERM came after its trap, so a retry happens only when the run proved nothing; it can never hide a wrong signal. Scratch diff: 27 lines in this test. Use `let limit = 300; let error; let ms;` rather than the destructuring I used in scratch. Mutation checks on the fixed test all fail it: killGraceMs 0 gives SIGKILL where SIGTERM is expected, killGraceMs graceMs/3 gives 'the kill came after 805 ms', and a gitAsync with no timeout gives 'a call past its limit returned'. Leave gitAsync, proc.mjs and GIT_STOP_GRACE_MS unchanged.
- **LEAD-227: a test pins the water_flow_stills watchedTools entry (scripts/gate/display-run.test.mjs).** Add `import { ENGINE_ARGS, SCRIPT as WATER_FLOW } from "../water-flow-stills.mjs";`. Importing it is safe because its main() runs only under isMain. In capture(), add "water_flow_stills.gd" to the list of live tool files it copies. Point the existing test 'Mac library captures keep the producer resolution and plant while forcing the embedded backend' at the real producer: add `script: WATER_FLOW` and replace `engineArgs: ["--resolution", "800x600"]` with `engineArgs: ENGINE_ARGS`. The resolution assertion becomes "1280x720". Keep reference: true, the RENDER_PLANT check and the '--embedded' check. That test is already about the library producer. Before the change it ran the probe script, which three other tests already cover, so no coverage is lost. Now it fails when the water pin or key is wrong, when water_flow_stills.gd or offscreen_window.gd is edited without a re-pin, or when water-flow-stills.mjs's SCRIPT drifts from the key. Scratch diff: 13 lines. If the reviewer would rather not retarget an existing test, a separate test of about 8 lines that calls runWindowed({ ...capture(scratch()), script: WATER_FLOW, engineArgs: ENGINE_ARGS }) and asserts exit 0 does the same job.
- **LEAD-227 doc half.** No change. picture-proof.md names no flags for the tool. The deleted usage header must not come back as a comment (writer rule 5), and the flags are stated by the code that parses them (water-flow-stills.mjs toolArgs, water_flow_stills.gd _initialize), which agree.

**Left, with reasons.**
- scripts/lib/git.mjs and scripts/lib/proc.mjs: gitAsync behaves correctly. Only the test's timing assumption was wrong.
- Raising the fixed limit, for example to 2000 ms: it would add about 3.4 s to every run and still be a race. The marker retry costs nothing when the machine is idle.
- Restoring water_flow_stills.gd's 17-line usage header: writer rule 5 forbids adding comments, and no live page names the flags.
- picture-proof.md: it already says a qualified tool needs an entry in watchedTools and in display-run.test.mjs, so this unit makes the page true for water_flow_stills and the page needs no edit.
- The sync git() SIGKILL test (git.test.mjs:145): it uses spawnSync with a 500 ms timeout and killSignal SIGKILL straight away, so it has no TERM race.

**Done looks like.** Under a scratch run with 24 parallel copies wrapped in `taskpolicy -c utility` while CPU burners and fork loops run, the kill test passes every time. On the unchanged tip it fails 28/48 and 31/48 under that load. Alone it still passes in about 2.1 s. Planting killGraceMs 0, killGraceMs graceMs/3 or a gitAsync with no timeout still fails it. In display-run.test.mjs, changing the water_flow_stills pin, renaming its key or editing water_flow_stills.gd without a re-pin each fail exactly one test, and the unchanged pins pass 10/10. The writer reproduces the load evidence in its PR text with its own scratch script, and states that the case-1 bound ms < limit + grace is the same claim as before. The plain sketch:fast call, sketch:lint, npm test, format-changed and lint:js are green. No other file changes, and the lint baseline is regenerated by the tool only if it changes.

**Focused tests.**
- node --test scripts/lib/git.test.mjs
- node --test scripts/gate/display-run.test.mjs
- node scripts/ci/node-tests.mjs --shuffle (or npm test)
- Load evidence: 24 parallel copies of `taskpolicy -c utility node --test --test-name-pattern='gitAsync stops' scripts/lib/git.test.mjs` while `yes > /dev/null` x18 and 8 `/bin/sh -c` fork loops run, before and after the change. My scratch harness is /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t21/load.sh with sum.sh, which classifies each failure.

**Risks.**
- The writer rule against loosening assertions: case 1's bound goes from the literal ms < 1500 to ms < limit + grace (1800 at the first try). It states the same property, that the caller did not wait out the grace, but a reviewer may read it as a looser assertion. The PR text must explain this.
- On a machine so slow that the stand-in cannot write its marker within 4.8 s, the test now fails with an explicit 'never reached' message instead of a wrong-signal message. That failure would be honest, not flaky.
- Worst-case time for the kill test rises to about 14 s under heavy load (300 + 1200 + 4800 + 1500 plus case 1). That is still within its 60 s timeout.
- Retargeting the library-capture test makes display-run.test.mjs import scripts/water-flow-stills.mjs, so a change to that script now selects this test. That helps, but it is a new import edge.

**Not settled.**
- I did not reproduce the Gate's exact situation (five writers starting at once). My reproduction used macOS QoS throttling plus CPU and fork load, which gives the same two symptoms. The mechanism is shown by the shell-startup race and by the fix removing every failure under the same load, not by a replay of the Gate's run.
- File overlap with the other four candidates: none. D9 touches stage pages and tests/unit/code_citations_case.gd; V10 touches tests/unit/world_reach_ins_case.gd and park_props/park_sites; G40 touches scripts/token-diff.mjs, scripts/lib/godot-test-runner.mjs and scripts/sketch-fast.mjs; C17 is GDScript run code. None of the eight in-flight units owns git.test.mjs or display-run.test.mjs, so T21 can land in any order.
- I did not run prettier or eslint on the scratch edits, because the scratch copy has no node_modules. The writer must run format-changed and lint:js.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/sketch-lint.test.mjs:11 has `import "./lib/git.test.mjs";`, so the kill test also runs inside sketch-lint.test.mjs. npm test therefore runs it twice, and a change to git.test.mjs also selects sketch-lint.test.mjs. This breaks nothing, but the scope's focused tests leave this file out, and the load worst case (about 17 s) also applies there. node-tests.mjs DURATION_HINTS_MS gives sketch-lint.test.mjs 2000 ms. That number is only a sharding hint, and the idle time does not change, so it needs no edit.
- scripts/lib/cli.test.mjs:12 READS_ARGV1 lists scripts/gate/display-run.test.mjs, because the sampler in the 'losing the sampler' test has `process.argv[1]` inside a `-e` string. The plan does not touch that line and must not. The new import of scripts/water-flow-stills.mjs is safe here because that file has no `process.argv[1]` text; it calls isMain() from cli.mjs.
- There is a pre-existing gap the scope did not mention, and it is not a blocker. watchedTools hashes only tools/water_flow_stills.gd and tools/offscreen_window.gd, but water_flow_stills.gd:3-6 also preloads res://src/world/terrain.gd, res://src/presentation/spillway_scenery.gd and res://src/core/app_shell.gd, which are not pinned. picture-proof.md:96 says 'SHA-256 of loaded files'. This is out of scope for T21 and should be reported as a new lead, not fixed here.

**Claims in the scope that are wrong.**
- Small: the scope gives the worst-case kill-test time under load as about 14 s. Adding it up, case 2 alone can take (300+1500)+(1200+1500)+(4800+1500) = 10.8 s, and case 1 can take about 6.3 s, so about 17 s in all. That is still under the 60 s test timeout, so this does not change the plan.
- No other claim was wrong. I re-checked each one. Both watchedTools pins for the water entry match the tip (shasum gave ad2227...8ae3 and ff202f...465d). runWindowed (display-run.mjs:94-96) forces reference:false, so keeping `reference: true` in the retargeted test does not reach the `only the W1-131 probe may draw the Gate reference` throw at display-run.mjs:260. scripts/water-flow-stills.mjs exports SCRIPT and ENGINE_ARGS (['--resolution','1280x720','--audio-driver','Dummy']), and these pass checkCaptureEngineArgs. No page in dated-records.json names picture-proof.md, display-run or git.test (0 hits).

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the plan. I found no plan that leaves less code.

LEAD-227: watchedTools and hasWatchedVersion are module-private, so retargeting the existing 'Mac library captures...' test is the smallest guard. It changes one import, one copied file name, `script: WATER_FLOW`, `engineArgs: ENGINE_ARGS` and the 1280x720 assertion.

LEAD-309: the ready-marker retry is the only fix that removes the shell-startup race without making every run slower.

Two small refinements:
(a) Assert the message with `error.message.startsWith(`git fetch passed its ${limit} ms limit`)` (or keep assert.match on an escaped literal). This avoids building a RegExp.
(b) Write it as `let limit = 300; let error; let ms;`, as the scope already says.

My reproduction on a scratch copy of d769d034f used the scout's harness with 16 parallel copies under `taskpolicy -c utility`, 12 `yes` burners and 6 fork loops. The unchanged test failed 1/16 (case2-SIGTERM-not-SIGKILL), and the fixed test passed 16/16. With the water pin's last hex digit changed, the unchanged display-run.test.mjs still passed 10/10, and the fixed one failed 1/10. With the unchanged pins, the fixed one passed 10/10. oxlint (scripts/ci/oxlint.json; eslint/no-await-in-loop is off) and oxfmt --check (scripts/ci/oxfmt.json) are both clean on the scout's scratch edits.

File overlap: none with D9, V10, G40 or C17, and none with the eight in-flight briefs. I grepped each brief for git.test|display-run|water.flow|proc.mjs|cli.test. The only hit was B12's mention of G36's cli.test.mjs, and G36 has already landed. T21 can land in any order.

**What the brief must carry.**
- Add `node --test scripts/sketch-lint.test.mjs` to the focused tests. It imports scripts/lib/git.test.mjs (line 11), so the kill test runs there too.
- Do not touch the sampler line in display-run.test.mjs that reads `process.argv[1]`. scripts/lib/cli.test.mjs READS_ARGV1 pins display-run.test.mjs as a file that reads argv[1], and removing that line would fail cli.test.mjs.
- In the PR text, explain that case 1's bound changes from `ms < grace` to `ms < limit + grace`, and that both state the same property: the caller returned before the kill timer. `error.signal === 'SIGTERM'` still proves it independently. Say that only a run whose stand-in wrote its ready marker is ever asserted, so a retry cannot hide a wrong signal.
- Keep the three mutation checks in the PR evidence (killGraceMs 0, killGraceMs graceMs/3, gitAsync with no timeout), each failing the fixed test. Add the display-run mutations: a wrong water pin, a renamed water key, and an edited water_flow_stills.gd, each failing exactly one test.
- Change only scripts/lib/git.test.mjs and scripts/gate/display-run.test.mjs. Leave scripts/lib/git.mjs, scripts/lib/proc.mjs, scripts/water-flow-stills.mjs, display-run.mjs, picture-proof.md and node-tests.mjs DURATION_HINTS_MS alone.
- Report as a new lead: the watchedTools entry for water_flow_stills.gd does not hash the three src files it preloads (terrain.gd, spillway_scenery.gd, app_shell.gd), so an edit to them does not withdraw the Mac qualification. Do not fix it in this unit.
- Load evidence: the writer runs its own scratch harness (parallel copies under `taskpolicy -c utility` plus CPU and fork load) on a scratch copy, before and after the change, and quotes the counts. Kill every load process at the end.
