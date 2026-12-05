# Scope of unit G67, round 67

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G67: every tool that runs ffmpeg, ffprobe or ssh has a time limit and fails clearly (lead LEAD-401). This slice covers probeSeconds in brief-check.mjs, runCommand in lyria-tune.mjs, and the Python ebur128 meters in package_core_packs.py, package_phase_tracks.py and check_mix.py.

**Why.** LEAD-401 is open (kind T, risk low). Real ffprobe and ffmpeg never return when their input never arrives. Measured in scratch with ffmpeg 9.0.2 and Node 26.13.1: on a FIFO, ffprobe and the ffmpeg ebur128 meter each sat until a 3 s spawnSync limit killed them (3 runs each, status null, signal SIGKILL, error ETIMEDOUT). Today none of the named sites has a limit. A hung probeSeconds blocks brief-check forever, and with it the pre-push check:briefs step. In scratch, the new test against the base file hung until the 40 s guard killed it.

Today the Python meters fail unclearly. A dead ffmpeg makes check_mix.meter raise ValueError('substring not found') and makes lufs_tp raise IndexError, because neither checks the exit status.

The patch is 25 changed source lines in 5 files plus three small tests. The new tests pass on the patched copy and fail on the base. The existing brief-check.test.mjs and lyria-tune.test.mjs pass 26/26 on both.

Real-run timings on the Mac Studio, synthetic 240 s audio:
- ffprobe duration: 22-40 ms (flac, mp3, wav).
- File ebur128 meter: 729-802 ms.
- Pipe ebur128 meter: 726-744 ms; 815-817 ms through the patched Python lufs_tp.
- mp3 encode of a 240 s WAV, as in lyria prepareEarGateAudio: 863-864 ms.
- ps: 1-20 ms. which: 1 ms.

The limits:
- ffmpeg and ffprobe: 60 s, the number G64 gave the audio gate. That is about 75x the slowest measured run.
- lyria runCommand: 10 min by default, for ffmpeg, ssh mkdir, scp and gemini-api.
- The lyria stage-3 ssh call (htdemucs split and master on the PC): 60 min.

A shared helper in scripts/lib is not smaller. The repo's pattern is a small private wrapper per file: run() in sketch-export, sketch-export-mac and sketch-appimage, runFfmpeg in audio-gate.mjs, start() in lib/git.mjs. The two Node sites here also fail in different shapes: brief-check returns null and shows an 'unchecked' row; lyria throws. Per-site options cost 2-3 lines each, and a lib module would add a layer for two callers.

**Files it would change.**
- scripts/brief-check.mjs
- scripts/brief-check.test.mjs
- scripts/music/lyria-tune.mjs
- scripts/ci/lyria-tune.test.mjs
- scripts/music/python-meters.test.mjs (new)
- sketches/core-loop/tools/ace/package_core_packs.py
- sketches/core-loop/tools/ace/package_phase_tracks.py
- sketches/core-loop/design-v3/score/check_mix.py

**Searches it ran.**
- git grep -c -P '\b(spawnSync|execFileSync|execSync)\(' TIP -- scripts ':!*.test.mjs' -> 37 files, all spawnSync. A scratch scanner that matched each call's parentheses over every non-test .mjs found 50 direct call sites: 13 with a timeout, 37 without. There are 0 execFileSync or execSync calls.
- git grep -n -P 'from "node:child_process"' TIP -- scripts ':!*.test.mjs' -> 46 files. Seven more files pass spawnSync in as an injected default (`spawn = spawnSync`): lib/git, ci/affected, ci/check-budget, ensure-node-modules, hooks/pre-push, ledger-audit, gate/installed-build-receipt. Each runs git or already has a limit (installed-build-receipt: 60 s), except check-budget, which wraps a CI step whose job limit bounds it.
- git grep -n -P '"(ffmpeg|ffprobe|ssh|scp|rsync|curl|gemini-api)"|\b(FFPROBE|FFMPEG)\b' TIP -- scripts ':!*.test.mjs' ':!scripts/audio-gate.mjs' -> 20 hits in 2 files. brief-check.mjs has 2 (FFPROBE at :14 and :43). lyria-tune.mjs has 18: ffmpeg at :926; ssh at :1059, :1084, :1314 and :1323; scp at :1063, :1159, :1315-1317 and :1345; gemini-api at :1177, :1207 and :1246; and 4 ffmpeg calls inside the embedded remote Python. Nothing else in scripts/ runs ssh.
- git grep -n -P 'ebur128' TIP -- ':!*.md' ':!*.tsv' -> 8 hits. Six are meters: audio-gate.mjs:210 (G64, timed), lyria-tune.mjs:699-704 (measure_ebur128 in the remote Python), check_mix.py:55, evolve.py:145, package_core_packs.py:259 and package_phase_tracks.py:154. The other 2 are a test fixture string (audio-gate.test.mjs:192) and the measure_ebur128 call sites.
- git grep -n -P "[\"']ffmpeg[\"']|[\"']ffprobe[\"']" TIP -- '*.py' -> 22 hits in 17 files. None has a timeout.
- git grep -n -P 'probeSeconds|FFPROBE' TIP -> 4 hits, all inside brief-check.mjs. The only caller is checkSpec at :203; no test imports probeSeconds today.
- grep runCommand in lyria-tune.mjs -> it is private (:899). runPipeline takes deps.runCommand (:1090). lyria-tune.test.mjs:274 injects a fake through deps on the dry-run path only.
- Python test runner search: no CI runner runs *_test.py. scripts/model-audit.test.mjs is the precedent for a Node test that runs python3. The ci.yml node-tests sparse checkout leaves out only asset folders, so tools/ace and design-v3/score are present. node-tests discovers scripts/**/*.test.mjs recursively; a new file gets DEFAULT_FILE_MS = 500.
- NODE_PATH_RULES in scripts/sketch-fast.mjs:181 maps non-JS paths to Node tests. It has no rule for tools/ace or design-v3/score.
- git show TIP:scripts/ci/dated-records.json | grep -c brief-check|lyria|check_mix|package_(core|phase)|scripts/music -> 0
- git grep line citations of the unit's files in *.md/*.json/*.tsv -> 1 hit, tools-tests.md:281 citing package_core_packs.py:36. The edit is at :258, so line 36 does not move.
- pool.tsv rows for the round-67 candidates: T54 is GDScript pins (LEAD-197, OS.get_name in tests/*.gd), so there is no overlap.

**Parts.**
- **brief-check probeSeconds (ffprobe).** scripts/brief-check.mjs: add a module-private `const PROBE_LIMIT_MS = 60_000;` after NATIVE_LENGTH_TOL. Change the signature to `export function probeSeconds(file, { timeout = PROBE_LIMIT_MS } = {})` and pass `{ encoding: "utf8", timeout, killSignal: "SIGKILL" }`. Keep the default in the destructuring: passing `timeout: undefined` through would turn the limit off. The rest stays: `r.error || r.status !== 0` returns null, and checkSpec writes the existing unchecked row 'ffprobe could not read the file length', which makes `--strict` exit 2. The option exists only so the test can use a 300 ms limit; checkSpec keeps calling probeSeconds(full).
- **lyria-tune runCommand (ffmpeg, ssh, scp, gemini-api).** scripts/music/lyria-tune.mjs: add two private consts above runCommand, `COMMAND_LIMIT_MS = 10 * 60_000` and `STAGE3_LIMIT_MS = 60 * 60_000`. Make it `export function runCommand(cmd, args, { timeout = COMMAND_LIMIT_MS, ...options } = {})` and spread `...options, timeout, killSignal: "SIGKILL"` after the existing encoding and maxBuffer. Before the existing `if (res.error) throw res.error;`, add `if (res.error?.code === "ETIMEDOUT") throw new Error(`${cmd} ${args.join(" ")} passed its ${timeout / 1000} s limit and was stopped`);`. Change `exit ${res.status}` to `exit ${res.status ?? res.signal}`, so a run killed from outside names its signal instead of printing 'exit null'. In runPipeline's stage-3 call (`exec("ssh", [opts.sshHost, `${REMOTE_PYTHON} ...`], { env })`, about :1322), pass `{ env, timeout: STAGE3_LIMIT_MS }`. All other calls keep the 10 min default.

Why export: the test needs to reach runCommand. buildGeminiEnv puts /opt/homebrew/bin and ~/.local/bin ahead of the caller's PATH, so a fake on PATH cannot win through runPipeline, and runPipeline already names runCommand in its deps. The deps fake in the dry-run test ignores options, so it still works. The recitation-filter catch around the Lyria music call (`/recitation|copyright/`) cannot match the timeout message, whose args are `music -m MODEL -f <promptFile> --body ... --out ...`.
- **Python ebur128 meters.** Change only these calls:
- package_core_packs.py lufs_tp (:258) and package_phase_tracks.py lufs_tp (:153): add `timeout=60, check=True` to the `subprocess.run(..., input=mix.tobytes(), capture_output=True)` call.
- check_mix.py meter (:55): add `timeout=60, check=True`.
- check_mix.py load (:47, the same file's ffmpeg decode, 125 ms measured): add `timeout=60` beside its existing check=True.

The result: a hung ffmpeg raises subprocess.TimeoutExpired "Command '[ffmpeg, ...]' timed out after 60 seconds". Python kills the child with SIGKILL. A dead ffmpeg raises CalledProcessError naming the command and the exit status, instead of today's ValueError or IndexError. The success path is unchanged: the patched meters read (-22.0 LUFS, -21.1 dBFS) on the same tone, with real ffmpeg exiting 0. No comments added.
- **Test: ffprobe site (brief-check.test.mjs).** Add `probeSeconds` to the import list and add one test, 'a probe that never returns is stopped at its limit and reads as no length'.

Steps: mkdtempSync(path.join(os.tmpdir(), 'brief-check-probe-')), then `spawnSync('mkfifo', [fifo])`. Assert `probeSeconds(fifo, { timeout: 300 }) === null` and that it took under 5 s. In finally, run rmSync(dir, { recursive: true, force: true }).

This test uses a FIFO with the real ffprobe, not a fake on PATH. On Linux, FFPROBE is the absolute '/usr/bin/ffprobe', which a PATH fake cannot shadow. A FIFO reproduces the real hang on both platforms. CI installs ffprobe, and the existing hash test already needs it. Scratch results: passes in 306-310 ms on the patch. Against the base, the file hung until the 40 s guard killed it.
- **Test: throwing wrapper site (scripts/ci/lyria-tune.test.mjs).** Import runCommand and add one fully synchronous test.

Setup: a mkdtemp folder holding a fake `ffmpeg` (`#!/bin/sh\nexec sleep 30\n`) and a fake `ssh` (`echo 'no route to host' >&2; exit 255`), both mode 0o755. Save process.env.PATH and put the folder first.

Assertions:
- `runCommand('ffmpeg', ['-i', 'raw.wav'], { timeout: 300 })` throws the message 'ffmpeg -i raw.wav passed its 0.3 s limit and was stopped' in under 5 s.
- `runCommand('ssh', ['pc', 'true'])` throws 'ssh pc true failed (exit 255): no route to host'.

In finally, restore PATH and rmSync the folder. The fake uses `exec`, so the kill reaches sleep and leaves no orphan; `pgrep 'sleep 30'` found 0 afterwards. Scratch results: passes in 389 ms. Against the base it fails because lyria-tune.mjs does not export runCommand.
- **Test: Python meter sites (new scripts/music/python-meters.test.mjs).** The test runs `python3 -I -c <harness> <sketch dir>` with env PATH = scratch folder first, holding a fake `ffmpeg`, and a 30 s outer timeout. The scratch folder comes from mkdtempSync and is removed in finally.

The harness:
- puts empty stand-ins for numpy and soundfile in sys.modules. None of the three modules uses numpy at import time; checked by importing them that way in scratch.
- puts tools/ace and design-v3/score on sys.path and imports check_mix, package_core_packs and package_phase_tracks.
- wraps subprocess.run so it asserts `timeout == 60` and passes `timeout / 200` (0.3 s) through.
- calls check_mix.meter, check_mix.load and both lufs_tp, giving lufs_tp a tiny stand-in PCM object (__radd__, astype and tobytes returning 8 bytes).
- prints the error type and `error.cmd[0]` for each call.

Two tests:
1. Fake `exec sleep 30` -> four 'TimeoutExpired ffmpeg' lines.
2. Fake `cat >/dev/null; exit 1` -> four 'CalledProcessError ffmpeg' lines.

Scratch results: both pass on the patch (1262 ms and 99 ms). Against the base both fail: the timeout check gets None, and there is no CalledProcessError. It needs no numpy, so it runs in the CI node-tests job, following the model-audit.test.mjs pattern of Node tests that run python3.

**Left, with reasons.**
- scripts/audio-gate.test.mjs hasLibvorbis (unit C32), scripts/gate/model-receipts.mjs:582 java -version (unit G66), scripts/sketch-fast.mjs:1008/1010 cp (unit G65): excluded by the brief.
- No shared helper in scripts/lib: each site would save fewer lines than the module costs, the two Node sites fail in different shapes, and the repo's pattern is a small private wrapper per file.
- Sites that cannot hang in practice (local, no input, measured or CPU-bound), so they get no limit:
- alpha-rc.mjs:341 and lib/proc.mjs:46 ps (1-20 ms).
- godot-home.mjs:97 which (1 ms).
- gate/pc.mjs:698/701 cp (local disk).
- dated-records.mjs:91 (local git).
- check-agents.mjs:639, far-faults.mjs:28/45 and registry-refs.mjs:86 python3 over local files (CPU only; not timed).
- ci/format-changed.mjs:73 (formatter, stdio inherit).
- redteam/run.mjs:260 (local node script).
- Node children bounded by their own limits:
- sketch-smoke runs (gate/six-pilots-receipt:129, solo-run:11, sound-recipes-receipt:69, map-standard-receipt:274, words-on-screen-receipt:112, ui-audit:153): sketch-smoke gives each Godot test TIMEOUT_MS through runProcess.
- tally and sketch-lint (pc.mjs:1165, release-gate-receipt:31, words-on-screen-receipt:96): local node.
- ci/node-tests.mjs:233: the runner itself.
- card-runner.mjs:242: every caller passes timeoutMinutes, and the call is wrapped in coreutils `timeout -k 60`.
- ci/check-budget: bounded by the CI job's limit.
- Godot and game runs with no limit, for a new lead (outside this unit's ffmpeg/ffprobe/ssh title; a limit needs Godot import readings, and the import stage has been seen at 107-453 s inside sketch:fast):
- import-stamp.mjs:155 and worktree-sandbox.mjs:675, Godot --editor --import. checkpoint.mjs:524 uses 600 s for the same command.
- frametime-check.mjs:429/507, mangohud game runs.
- redteam/eye.mjs:97, a filmed game run.
- sketch-export.mjs:525 runCloud.
- play.mjs:609: an interactive play window; no limit by design.
- The Python embedded in lyria-tune.mjs buildRemoteProcessorScript (4 ffmpeg calls, rubberband, htdemucs, and its own measure_ebur128): it runs on the PC over ssh, and from the Mac the new 60 min stage-3 ssh limit bounds it. A test would need the PC's music environment. This belongs in the follow-up Python lead.
- The other Python ffmpeg, ffprobe and rubberband calls, none of them timed: evolve.py (:49, and its own ebur128 meter at :145), check_score.py:36, gapfill.py:181, overnight.py:97, radio_takes.py:93, package_music.py encode :105, package_render_music.py:23/27, repage.py:73/79, the blender ffmpeg calls (anim_pilot_drop, anim_rivet_drop, compose_pilot_reactions, compose_pilot_retime, render_pilot_trio), and the rubberband calls in package_core_packs.py:91 and package_phase_tracks.py:137. Rubberband reads files, not stdin, and runs long, so it needs a measured limit. This is one follow-up lead.
- Deduplicating the two identical lufs_tp bodies into package_music.py is tempting but is a separate move with caller edits in level_packs.py; leave it.
- A NODE_PATH_RULES entry in scripts/sketch-fast.mjs, so sketch:fast picks python-meters.test.mjs when only the Python files change: that file belongs to G65. Without the rule, CI node-tests still runs the test on every push. Add the rule after G65 lands, if the Gate wants it.
- brief-check's unchecked message stays 'ffprobe could not read the file length' and does not say 'timed out'. Naming the cause would need a try/catch or a mixed return type for one message.

**Done looks like.** Every limit runs with SIGKILL, and a timeout or failure names the command:
- probeSeconds in scripts/brief-check.mjs: 60 s. A hang becomes the existing 'unchecked' row, which is never a pass under --strict.
- runCommand in scripts/music/lyria-tune.mjs (ffmpeg, ssh, scp, gemini-api): 10 min by default; the stage-3 ssh call (htdemucs split and master on the PC) gets 60 min. A timeout throws '<cmd> <args> passed its N s limit and was stopped', and a run killed from outside names its signal.
- The four Python ffmpeg calls (package_core_packs.lufs_tp, package_phase_tracks.lufs_tp, check_mix.meter and check_mix.load): timeout=60. The three meters also gain check=True, so a hung or dead ffmpeg raises TimeoutExpired or CalledProcessError naming ffmpeg, never a reading or an opaque parse error.

New tests: a FIFO probe in brief-check.test.mjs, fake ffmpeg and ssh on PATH in scripts/ci/lyria-tune.test.mjs, and fake ffmpeg on PATH in the new scripts/music/python-meters.test.mjs. Each finishes in under 2 s, cleans its scratch folder (and PATH where it changes it) in finally, and fails on the base. The existing brief-check and lyria-tune tests pass unchanged (26/26).

No comments added, no package.json edit, nothing a player sees or hears changes. The PR text names the limits, the runCommand export and the check=True behaviour change.

**Focused tests.**
- node --test scripts/brief-check.test.mjs scripts/ci/lyria-tune.test.mjs scripts/music/python-meters.test.mjs
- python3 -I -m py_compile sketches/core-loop/tools/ace/package_core_packs.py sketches/core-loop/tools/ace/package_phase_tracks.py sketches/core-loop/design-v3/score/check_mix.py
- node scripts/ci/node-tests.mjs --shuffle (the project rule for Node tests; checks the PATH restore under shuffle)
- node scripts/ci/format-changed.mjs on the changed .mjs files (the new throw lines pass 100 columns and will be rewrapped), then npm run sketch:lint
- npm run sketch:fast -- --base <stage> (rule 4)

**Risks.**
- Exporting runCommand widens lyria-tune.mjs's interface by one name, only for the test (rule 7). Mitigation: runPipeline already names runCommand in its deps, and a fake on PATH cannot reach it through runPipeline, because buildGeminiEnv puts /opt/homebrew/bin and ~/.local/bin first.
- probeSeconds gains an optional `{ timeout }` argument that exists only for the test, the same trade G64 made for meter().
- The limits for gemini-api (10 min), scp and ssh mkdir (10 min) and stage 3 (60 min) are not measured. This scout made no outside calls: no ssh to the PC, no paid API. Only the local ffmpeg, ffprobe, ps and which runs were timed, all on the Mac Studio; no Linux reading was taken.
- SIGKILL on a timed-out ssh kills only the local client. The remote stage-3 Python can keep running on the PC and collide with the next run in the same remote work folder.
- check=True on the three meters is a behaviour change: a dead ffmpeg now raises CalledProcessError instead of ValueError or IndexError. On success the readings are identical.
- The FIFO test needs the real ffprobe. Where it is missing, spawn fails with ENOENT, probeSeconds returns null at once, and the test passes without exercising the limit. CI installs ffmpeg and ffprobe. That open() on a FIFO blocks on Linux is POSIX behaviour, not measured here.
- The Python test pins timeout == 60 through its subprocess.run wrapper, and it breaks if one of the three modules starts using numpy or soundfile at import time.
- When only the Python files change, sketch:fast will not pick python-meters.test.mjs: there is no NODE_PATH_RULES entry, and adding one would edit G65's sketch-fast.mjs. CI node-tests still runs it.
- Pre-push runs check:briefs whenever brief-check.mjs changes; that is expected and quick.

**Not settled.**
- The actual run times of Lyria generation, the gemini-api analyze calls and the htdemucs stage 3 on the PC; the chosen limits are generous guesses.
- Whether reviewers accept exporting runCommand, or prefer leaving lyria-tune with only the limit and no test of it.
- Whether the brief-check unchecked row should say 'timed out'; this plan keeps the existing wording.
- Overlap: no file-level overlap with G65, C32, C33, C34, G66, T53 or T54, and no unit is in flight, so no landing order is needed. The only soft link is the optional NODE_PATH_RULES entry in sketch-fast.mjs, which would follow G65.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/tools/ace/level_packs.py:31, :34 and :40 call package_phase_tracks.lufs_tp (`import package_phase_tracks as P`). None of them catches an exception, so check=True only changes the error type there (CalledProcessError instead of IndexError). It breaks no test. The PR text should name it.
- sketches/core-loop/design-v3/sound/gate_cue.py:69 and overnight.py:146 run check_mix.py as a child process. A dead ffmpeg now ends check_mix with a CalledProcessError traceback instead of a ValueError. The exit is non-zero either way, so no caller changes.
- scripts/music/lyria-tune.mjs regenerateRemoteStemHashes (:1059, :1062, :1084) calls runCommand directly, not through deps. The ssh at :1084 runs a remote `cp -a` of music_ace plus `node scripts/audio-gate.mjs --write-stem-hashes` on the PC, not just a mkdir. It falls under the 10 min default, and nobody has measured that run.
- scripts/music/mx:62 (`mx mp3`, a bash ffmpeg encode with no limit) does not appear in the scope's searches or its leave list. The searches matched only quoted names. It is run by hand on a regular file and cannot block on input, so leave it, but say so.
- scripts/redteam/run.mjs:325 (`node scripts/cloud/export-headless.mjs`, maxBuffer only, no timeout) is missing from the leave lists. It belongs with the Godot or export runs for the follow-up lead, not this unit.
- play.mjs:668/671, which G64 listed as untimed, are in fact timed through shotSpawnOptions (SHOT_TIMEOUT_MS, SIGKILL) and shotLaunchFailure (ETIMEDOUT). That is a precedent for the per-site pattern, not a missed site.

**Claims in the scope that are wrong.**
- The scope says lyria runCommand's 10 min default covers 'ffmpeg, ssh mkdir, scp and gemini-api'. It also covers the regenerateRemoteStemHashes ssh, which copies the music_ace folder and runs the audio gate remotely. The limit is still plausible, but that run is not measured.
- The scope says the lyria test must save and restore process.env.PATH. It need not. I checked on Node 26.13.1 that spawnSync resolves the command through options.env.PATH: a fake ffmpeg passed as `{ env: { ...process.env, PATH: dir + ':' + process.env.PATH } }` gave status null, signal SIGKILL and ETIMEDOUT in 304 ms, the fake ssh exited 255 with 'no route to host', and 0 `sleep 30` processes were left. runCommand already spreads options, so the test can pass env and touch no global state.

**Overlap with the unit in flight.**
- No file-level overlap. The plan's files are scripts/brief-check.mjs, scripts/brief-check.test.mjs, scripts/music/lyria-tune.mjs, scripts/ci/lyria-tune.test.mjs, the new scripts/music/python-meters.test.mjs, sketches/core-loop/tools/ace/package_core_packs.py, sketches/core-loop/tools/ace/package_phase_tracks.py and sketches/core-loop/design-v3/score/check_mix.py. None of them is named in a pool.tsv row of another round-67 candidate (grep of pool.tsv for these names hits only LEAD-21, LEAD-299, LEAD-392 and LEAD-401, all landed or this lead). No unit is in flight.
- Soft link only: a NODE_PATH_RULES entry in scripts/sketch-fast.mjs (G65's file) would let sketch:fast pick python-meters.test.mjs when only the .py files change. It is optional and can follow G65. CI still runs the test, because affected.mjs sets node=true for any sketches/core-loop path.
- Touching scripts/ci/lyria-tune.test.mjs matches CI's WORKFLOW_PATTERN (`^scripts/ci/`), so this PR's CI also runs the web and docs jobs. That costs CI time only and is no conflict.

**The plan the check recommends.** Keep the scope's plan: per-site limits, no scripts/lib helper (play.mjs shotSpawnOptions and audio-gate runFfmpeg are the same per-file pattern), probeSeconds with an optional `{ timeout }`, and runCommand exported with a 10 min default plus 60 min for stage 3. One cut makes it smaller: the lyria-tune test passes `env: { ...process.env, PATH: <scratch>:<PATH> }` through runCommand's options instead of changing process.env.PATH, which removes the save-and-restore of PATH. Its finally block then only removes the scratch folder. I checked the Python part in scratch with the scope's patch (timeout=60, plus check=True on the three meters and timeout=60 on load) and a harness that stubs numpy and soundfile and divides the timeout by 200: all four calls raised TimeoutExpired naming ffmpeg in 1.27 s total, with 0 orphan sleeps. The FIFO probe with real ffprobe 9.0.2 and a 300 ms limit returned status null, signal SIGKILL and ETIMEDOUT in 302 ms.

**What the brief must carry.**
- lyria-tune test: pass the fake folder through `runCommand(cmd, args, { timeout: 300, env: { ...process.env, PATH: `${dir}:${process.env.PATH}` } })` and leave process.env alone. Keep the full PATH after the fake folder, so the fake's `exec sleep 30` can still find sleep.
- brief-check FIFO test: besides 'returns null in under 5 s', assert that it took at least about 250 ms. Without that, a machine with no ffprobe returns null at once from ENOENT and the test passes without exercising the limit. Alternatively skip the test when `spawnSync(FFPROBE, ['-version'])` fails.
- The PR text names the check=True error-type change and its callers: level_packs.py (3 lufs_tp calls, no except), and gate_cue.py:69 and overnight.py:146, which run check_mix.py as a child process. Each now gets CalledProcessError or TimeoutExpired naming ffmpeg, where it used to get ValueError or IndexError.
- The PR text says the 10 min default also bounds the regenerateRemoteStemHashes ssh (a remote cp -a plus audio-gate --write-stem-hashes on the PC). It also says ssh without BatchMode can sit on a /dev/tty password prompt until the limit; adding `-o BatchMode=yes` is a behaviour change and stays out.
- Add to the leave list: scripts/music/mx mp3 (an ffmpeg encode run by hand on a file, which cannot block on input) and scripts/redteam/run.mjs:325 (a node export child with no limit; it goes to the Godot/export follow-up lead).
- Do not edit scripts/sketch-fast.mjs (G65), scripts/audio-gate.test.mjs (C32) or scripts/gate/model-receipts.mjs (G66). project-guide/handoff/shared/structure-sweep/tools-tests.md cites package_core_packs.py:36, but that page is frozen in scripts/ci/dated-records.json, so leave it even if lines move.
- Name the searches and what they found. `git grep -c -P '\b(spawnSync|execFileSync|execSync)\(' TIP -- scripts ':!*.test.mjs'` gives 37 files. `git grep -n -w -P '(ssh|scp|rsync|ffmpeg|ffprobe|curl)' TIP -- scripts ':!*.test.mjs' ':!*.md' ':!scripts/audio-gate.mjs' ':!scripts/music/lyria-tune.mjs'` finds only brief-check.mjs, sound-levels-receipt.mjs (which goes through audio-gate), mx:62 and the strip-comments regex. ebur128 meters: 6, as the scope says. Python files with a quoted ffmpeg or ffprobe: 22 hits in 17 files.
