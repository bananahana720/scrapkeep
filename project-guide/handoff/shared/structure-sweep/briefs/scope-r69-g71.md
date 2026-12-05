# Scope of unit G71, round 69

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G71: Every ffmpeg, ffprobe and rubberband call in the music Python tools has a time limit (LEAD-410)

**Why.** At tip b483ae7ed, 19 ffmpeg, ffprobe and rubberband calls in 12 music Python files have no time limit. Three more untimed ffmpeg encodes sit in Blender evidence tools. A stalled decoder, or `-stream_loop -1` on an empty input (radio_takes), hangs an overnight or packaging run with no message. In overnight.py, a hang inside `one()` also stops the loop that is meant to record a failed cue and move on. The fix is one keyword per call, and failures already name the command: `TimeoutExpired` and `CalledProcessError` both carry `cmd`. No output changes. No file is owned by a round-68 unit, so the unit is not held.

**Files it would change.**
- sketches/core-loop/design-v3/sound/evolve.py
- sketches/core-loop/design-v3/sound/gapfill.py
- sketches/core-loop/design-v3/sound/overnight.py
- sketches/core-loop/design-v3/sound/radio_takes.py
- sketches/core-loop/design-v3/sound/gate_cue.py
- sketches/core-loop/design-v3/sound/grid_stretch.py
- sketches/core-loop/design-v3/score/check_score.py
- sketches/core-loop/tools/ace/package_music.py
- sketches/core-loop/tools/ace/package_render_music.py
- sketches/core-loop/tools/ace/repage.py
- sketches/core-loop/tools/ace/package_core_packs.py
- sketches/core-loop/tools/ace/package_phase_tracks.py
- sketches/core-loop/tools/blender/anim_pilot_drop.py
- sketches/core-loop/tools/blender/anim_rivet_drop.py
- sketches/core-loop/tools/blender/render_pilot_trio.py
- scripts/music/python-meters.test.mjs

**Searches it ran.**
- git grep -n -P 'subprocess\.' b483ae7ed -- 'sketches/core-loop/tools/*.py' 'sketches/core-loop/design-v3/score/*.py' (and **/*.py): 70 rows. They include the lead's tools/ace and score calls and the Blender ffmpeg encodes, but the lead's evolve, gapfill, overnight and radio_takes live in design-v3/sound, not score/.
- git grep -n -P '\b(subprocess|Popen|check_output|check_call|os\.system|os\.popen)\b|ffmpeg|ffprobe|rubberband|sox\b' b483ae7ed -- 'sketches/core-loop/design-v3/sound/*.py' 'sketches/core-loop/design-v3/score/*.py' 'sketches/core-loop/tools/ace/*.py': ffmpeg, ffprobe or rubberband calls in the 8 files the lead names, plus 2 rubberband calls the lead missed (gate_cue.py:56 and grid_stretch.py:46). spice.py and radio_remake.py run only demucs, ACE and child Python.
- AST scan (python3 -I over a git archive copy at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g71-scope) of every run, check_output or Popen call whose first argument is a list starting with 'ffmpeg', 'ffprobe' or 'rubberband': 29 rows. 4 are already timed (check_mix:47 and 55, package_core_packs:258, package_phase_tracks:153, from G67). 18 music calls are untimed: check_score 1, evolve 3, gapfill 2, gate_cue 1, grid_stretch 1, overnight 2, radio_takes 2, package_core_packs 1, package_phase_tracks 1, package_render_music 2, repage 2. 2 are fixtures in repage_test.py. 5 are Blender (3 run, 2 Popen). The scan misses package_music.py:108, whose argument list is held in a variable named `cmd`, which makes 19 untimed music calls.
- node import of the scratch copy, buildRemoteProcessorScript() piped to the same AST scan: 5 untimed calls in the lyria-tune.mjs stage-3 remote Python. They are ffmpeg at template lines 506, 552, 700 and 729 and rubberband at 548, plus 2 untimed demucs runs. The remote script also calls package_music.encode, so timing encode covers its Ogg writes.
- git grep -n -P 'python-meters|check_mix|package_core_packs' entropy/g68-ci-routes-cited-pages -- scripts/sketch-fast.mjs: G68 adds the rule `python meters`, match `/^tools\/ace\/(?:package_core_packs|package_phase_tracks|package_music|repage)\.py$|^design-v3\/score\/check_mix\.py$/`, which routes to scripts/music/python-meters.test.mjs.
- git diff --name-only on every in-flight branch (c34, g67, g69, t55, t56) filtered to tools/ace, design-v3/(score|sound), python-meters, lyria-tune and the Blender anim files: 0 hits on each.
- git grep -n -P 'repage_test|package_render_music|grid_stretch|gate_cue\.py' b483ae7ed -- scripts '*.json' '*.mjs' .github: 0 hits. No runner calls repage_test.py.
- Timing on the Mac: ffmpeg ebur128 over 240 s of stereo pink noise took 3 s. The Mac has no rubberband and no libvorbis, so neither could be timed.

**Parts.**
- **60 s limit on decode, meter, resample-and-cut, page copy and Ogg encode (11 calls).** Add `timeout=60` to: check_score.load (check_score.py:36); evolve.load (evolve.py:49); evolve.lufs (evolve.py:145, which also gets `check=True` because it has none and a failed meter now dies on `log.rindex`); gapfill.source ffmpeg (gapfill.py:181); overnight.one ffmpeg `run([...], timeout=60)` (overnight.py:97, where `run` forwards **kw and already sets check=True); radio_takes.source ffmpeg (radio_takes.py:93, the `-stream_loop -1` call); package_music.encode (package_music.py:108); package_render_music.read_stem ffprobe and ffmpeg check_output (package_render_music.py:22 and 27); repage.pcm_sha and repage.repage (repage.py:73 and 79). Why 60 s: each call handles at most a few minutes of audio, and the timeout is the same as G67's meters. The measured ebur128 pass over 240 s of stereo took 3 s, a margin of about 20 times. In package_music.encode, put the argument list directly into `subprocess.run(...)` and delete the `cmd` variable, so the static pin sees the call. The arguments do not change.
- **600 s limit on every rubberband --fine stretch (8 calls).** Add `timeout=600` to: evolve.shift (evolve.py:344); gapfill.source (gapfill.py:180); gate_cue.main (gate_cue.py:56); grid_stretch.main (grid_stretch.py:46); overnight.one `run([...rubberband...], timeout=600)` (overnight.py:96); radio_takes.source (radio_takes.py:91); package_core_packs.stretch (package_core_packs.py:91); package_phase_tracks stretch loop (package_phase_tracks.py:137). Why 600 s: the R3 `--fine` engine is the slowest step in these tools, and one input is at most a full render or stem of a few minutes. Ten minutes matches lyria-tune's COMMAND_LIMIT_MS for the same tool. Its real speed is not measured, because rubberband is not on the Mac (see unsettled).
- **300 s limit on the Blender x264 encodes run through subprocess.run (3 calls).** Add `timeout=300` to the ffmpeg call in anim_pilot_drop.py:185 (34 frames at 720x540), anim_rivet_drop.py:269 (34 frames) and render_pilot_trio.py:60 (one trio video). All three already have check=True. Why 300 s: each encodes already-rendered PNGs with libx264, seconds of work, and 300 s leaves room for a loaded machine.
- **Pin: one static test in scripts/music/python-meters.test.mjs.** Add one test that runs `python3 -I -c SCAN` with the sketch directory. SCAN ast-parses every `tools/ace/*.py` except `*_test.py`, `design-v3/score/*.py`, `design-v3/sound/*.py`, and the three Blender files. It reports each Call to `run`, `check_output` or `Popen` (attribute or bare name, so overnight's `run` helper counts) whose first argument is a list literal starting with ffmpeg, ffprobe or rubberband, together with its `timeout` keyword value. Node asserts no row lacks a timeout. It also asserts the rows-per-file map equals a literal, so a scanner that finds nothing cannot pass, and that ffmpeg and ffprobe rows carry 60 (300 in the Blender files) and rubberband rows carry 600. The scan imports no tool module, so it needs no numpy, soundfile or scipy stubs. Keep the two existing behaviour tests unchanged; they already show, for the same subprocess.run mechanism, that a timeout kills a hung fake ffmpeg (`TimeoutExpired ffmpeg`) and that check=True names the command (`CalledProcessError ffmpeg`). Why static, not more behaviour tests with stubs: importing evolve.py would need a scipy.signal stub and a numpy with `random.default_rng`, since evolve calls it when imported. Also, 8 of the calls sit inside long functions (overnight.one, gate_cue.main, grid_stretch.main, package_core_packs.stretch, the package_phase_tracks stretch loop, gapfill.source and radio_takes.source after a tempo read), which only run past fakes for sf.read, sf.info and cut_loops. That is more code than the fix. Run the test once on the unchanged code to see it fail, then make the edits.
- **Shared helper: rejected.** Do not add a shared Python helper. The tools import from four different sys.path roots (tools/ace, design-v3/score, design-v3/sound, tools/blender), and evolve and check_score run as child processes with `-I`. A helper module would need import setup in every file, a new layer, for what is one keyword per call. The stdlib exceptions already name the command.

**Left, with reasons.**
- The 5 untimed ffmpeg and rubberband calls in lyria-tune.mjs's stage-3 remote Python (template lines 506, 548, 552, 700, 729). Leave them to the round-69 unit that owns scripts/music/lyria-tune.mjs. G70 ('Node scripts that run ... ssh') is the likely owner, through LEAD-415 and LEAD-416. If G70 does not list lyria-tune.mjs, G71 may take it: 5 keyword edits inside the template string, using the same limits, plus feeding buildRemoteProcessorScript() into the same AST scan. Two units must not both own the file. If both want it, land G70 first and let G71 rebase.
- The Popen-streamed ffmpeg encodes in tools/blender/compose_pilot_reactions.py:31 and compose_pilot_retime.py:25. `process.wait(timeout=)` would not cover a stdin write that blocks while ffmpeg stalls. Switching to subprocess.run(input=...) would buffer about 1.7 GB (270 frames at 1920x1080 RGB). A real fix changes how the frames are streamed, which is beyond this unit. Record it as a new lead.
- The demucs, ace_lab.sh, `evolve.py master` and `check_score.py`/`check_mix.py` child runs in gapfill, overnight, radio_takes, gate_cue, spice and radio_remake. They are GPU renders or Python children, not ffmpeg steps; their inner ffmpeg calls become timed through this unit. A render limit is its own lead.
- The fixture ffmpeg calls in tools/ace/repage_test.py:30 and 33. They are test fixtures run only by hand (no runner references the file), and they synthesise 6 s and 4 s of audio.
- The ImageMagick `montage`, `fc-match`, git and mojulo calls under tools/blender. They are outside LEAD-410.
- Widening the sketch:fast rule. G68 owns scripts/sketch-fast.mjs, so a later unit should widen G68's `python meters` NODE_PATH_RULES match to `/^tools\/ace\/[^/]+\.py$|^design-v3\/(?:score|sound)\/[^/]+\.py$|^tools\/blender\/(?:anim_pilot_drop|anim_rivet_drop|render_pilot_trio)\.py$/`, so an edit to any scanned file sends python-meters.test.mjs to the run. G71 does not edit sketch-fast.mjs.

**Done looks like.** The 22 named call sites each pass the stated timeout: 11 at 60 s, 8 rubberband at 600 s and 3 Blender encodes at 300 s. evolve.lufs also passes check=True. package_music.encode's argument list is written inside the call, and the `cmd` variable is gone. No other line changes: no argument, output path or number. The new static test in scripts/music/python-meters.test.mjs fails on b483ae7ed and passes on the branch. The two existing G67 tests pass unchanged. No comment is added, package.json is not touched, and no dated record is edited. The PR text names the limits and why each was chosen, and lists the Popen pair and the lyria-tune remote calls (unless taken) as leads.

**Focused tests.**
- node --test scripts/music/python-meters.test.mjs (run it on the base first to see the new test fail, then on the branch)
- python3 -I -m py_compile on each of the 15 edited .py files
- node scripts/ci/node-tests.mjs --shuffle (python-meters is under scripts/, so it is in node-tests' scope)
- npm run sketch:fast -- --base <stage> (rule 4; no Godot file changes, so it should pick no Godot tests)
- Optional, on the Linux PC where libvorbis and rubberband are installed: python3 sketches/core-loop/tools/ace/repage_test.py, to show repage and package_music.encode still produce the same bytes

**Risks.**
- Rubberband speed is not measured. If `--fine` on a long stem runs slower than about 2.5 times the audio length on the PC, 600 s would stop a working packaging run. Mitigation: it fails loudly with the command named, and the limit can be raised in one place per call.
- package_core_packs.stretch runs 4 stems by 2 mixes by 3 cues serially, 24 calls. The 600 s limit applies to each call, not the whole loop, so a slow but working batch is not stopped early.
- overnight.one's broad `except Exception` logs `traceback.format_exc()[-600:]` for TimeoutExpired, not `e.stderr`. The command is still named in the message, and the night carries on to the next cue, which is the intent.
- The static scan only sees calls whose first argument is a list literal. A later call built through a variable would escape it; the exact rows-per-file map catches any count that drops, but not a new call added through a variable.

**Not settled.**
- How fast rubberband `--fine` (R3) runs on the PC for a full stem. It is not installed on the Mac, so the 600 s choice is reasoned, not measured.
- libvorbis encode speed for package_music.encode. The Mac ffmpeg has no libvorbis; 60 s is reasoned from Ogg clips being short (a few minutes at most) and libvorbis running far faster than real time.
- Whether G70 claims scripts/music/lyria-tune.mjs, which decides who times its 5 remote-script calls. The Gate should settle it when it fixes round-69 file ownership.
- Overlap with the other round-69 candidates: none at the file level, as far as reading their titles shows. F6 is formal models, W13 the src/world park helpers, D22 the citation check and src paint, T57 .gd tests, C35 src material caches. Only G70 may share a file (lyria-tune.mjs, see above). I could not see those units' file lists.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/tools/ace/package_render_music_test.py: a by-hand fixture test that calls package_render_music.package_render, so read_stem's ffprobe and ffmpeg check_output and package_music.encode run there with real ffmpeg. It does not monkeypatch subprocess, so the new timeout= keywords cannot break it. The scope's search covered only scripts, json, mjs and .github, so the file is missing from its list. Like repage_test.py, no runner calls it. It is worth adding to the optional Linux check.
- sketches/core-loop/tools/ace/level_packs.py:23 imports package_music.encode, so its Ogg writes become limited too. That is fine: they are short clips, and no edit is needed. The scope named only lyria-tune's remote script as an indirect caller.
- scripts/music/mx:62 runs a shell ffmpeg encode (`ffmpeg -v error -y -i "$1" -b:a 160k "$2"`) with no limit. It is not Python, so it is outside LEAD-410. Record it as a new lead. Do not take it here.

**Claims in the scope that are wrong.**
- The lyria-tune.mjs line numbers given as 506, 548, 552, 700 and 729 are lines inside the template string. In the file the calls are at 507, 549, 553, 702 and 730 (git grep -n). This matters only if a unit takes those calls.
- Not wrong, only incomplete: G68's `python meters` rule in scripts/sketch-fast.mjs on entropy/g68-ci-routes-cited-pages (lines 217-220) already matches package_music.py and repage.py. The widening left for a later unit has to add design-v3/sound/*.py, design-v3/score/check_score.py, tools/ace/package_render_music.py and the three Blender files. The scope's proposed regex does cover all of them. CI needs no rule: scripts/ci/affected.mjs sets node=true for any `^sketches/core-loop/` change, because GODOT_PATTERN implies node.

**Overlap with the unit in flight.**
- None with round 68. `git diff --name-only b483ae7ed...<branch>` on entropy/c34-sound-route, g68-ci-routes-cited-pages, g69-guard-gaps, t55-reset-purity-shapes and t56-frames-helper, filtered to tools/ace, design-v3/(score|sound), python-meters, lyria-tune and the tools/blender anim/render_pilot files, found 0 hits on each. G68 owns scripts/sketch-fast.mjs, so the rule widening has to wait for a later unit, as the scope says.
- Round 69: only G70 may touch nearby files. LEAD-415 (pin PROBE_LIMIT_MS, COMMAND_LIMIT_MS and STAGE3_LIMIT_MS in lyria-tune) points G70 at scripts/music/lyria-tune.mjs and lyria-tune.test.mjs, and G71 leaves both alone. D22 (citation check, Python names) touches the citation check and src paint code, with no file shared with G71. F6, W13, T57 and C35 share no file with G71. scripts/music/python-meters.test.mjs is claimed by no other candidate's leads.

**The plan the check recommends.** The scope's plan is already the plan with the least code: one keyword per call, no helper, and one static AST pin. I re-ran its AST scan over a git-archive copy (python3 -I, every run, check_output or Popen call whose first argument is a list literal starting with ffmpeg, ffprobe or rubberband). It found 30 rows under sketches/core-loop:
- 4 already timed at 60 (check_mix:47 and :55, package_core_packs:258, package_phase_tracks:153).
- 18 untimed music calls, at exactly the lines the scope names.
- 2 fixture calls in repage_test.py.
- 3 Blender run encodes (anim_pilot_drop:185, anim_rivet_drop:269, render_pilot_trio:60).
- 2 Blender Popen calls (compose_pilot_reactions:31, compose_pilot_retime:25).

With package_music.py:108 (the `cmd` variable), that makes 19 untimed music calls in 12 files plus the 3 Blender encodes, which confirms the 22 sites.

Other checks:
- `git grep -n -P 'ffmpeg|ffprobe|rubberband|sox\b' b483ae7ed -- '*.py'` outside design-v3/score, design-v3/sound and tools/ace finds only the 5 Blender rows.
- No record pins a hash of any edited file. The registry.d pilot_*_anim.json files name anim_*_drop.py only as a recipe string.
- No test monkeypatches the edited calls. The G67 harness wraps subprocess.run only while lufs_tp, load and meter run, so the 600 s rubberband limit in package_core_packs.stretch and package_phase_tracks does not trip its timeout==60 assert.
- The CI node-tests sparse checkout leaves out only assets and addons, so design-v3/sound and tools/blender are present for the static scan.

One small simplification for the pin: keep the rows-per-file literal map, which has 16 files and 26 rows. Its expected counts are check_mix 2, check_score 1, evolve 3, gapfill 2, gate_cue 1, grid_stretch 1, overnight 2, radio_takes 2, package_core_packs 2, package_phase_tracks 2, package_render_music 2, repage 2, package_music 1, and 1 in each Blender file. Make one assertion cover the limits: every row's timeout equals 60 for ffmpeg and ffprobe (300 in tools/blender) and 600 for rubberband. A separate "no row lacks a timeout" assertion then adds nothing.

Land order: G71 is independent of round 68 and can land in any order with the other round-69 units. G70 lands first only if the Gate later moves the lyria-tune remote calls into G71.

**What the brief must carry.**
- Add `npm run sketch:lint` to the checks. sketch-lint reads every tools/**/*.py with rules L3, L17 and L25 (scripts/sketch-lint.mjs:2394-2420), so edits to the tools/ace and tools/blender files are linted.
- Name both indirect callers so the reviewer can check them: tools/ace/level_packs.py and the remote script in scripts/music/lyria-tune.mjs (line 489) import package_music.encode. Both get the 60 s encode limit without an edit. Also list tools/ace/package_render_music_test.py next to repage_test.py as an optional by-hand check on the Linux PC, where libvorbis and rubberband are installed.
- Write out the literal rows-per-file map: 16 files, 26 rows (counts in better_plan). The scan covers tools/ace/*.py except *_test.py, design-v3/score/*.py, design-v3/sound/*.py and the three Blender files. It must see overnight's bare `run(...)` helper and the `subprocess.check_output` calls in package_render_music. It must not see compose_pilot_reactions.py or compose_pilot_retime.py.
- In package_music.encode, write the argument list directly inside subprocess.run(...) and delete the `cmd` variable in the same commit. The arguments and their order stay byte for byte the same.
- In the PR text, say that evolve.lufs's new check=True changes only which exception a failed meter raises: CalledProcessError naming ffmpeg instead of a ValueError from log.rindex. The success path is unchanged.
- Record three new leads in the PR text: the Popen-streamed encodes in compose_pilot_reactions.py:31 and compose_pilot_retime.py:25; the shell ffmpeg encode at scripts/music/mx:62; and widening G68's `python meters` NODE_PATH_RULES match, once G68 lands, to `^tools/ace/[^/]+\.py$|^design-v3/(?:score|sound)/[^/]+\.py$|^tools/blender/(?:anim_pilot_drop|anim_rivet_drop|render_pilot_trio)\.py$`. The 5 calls in lyria-tune.mjs's remote script (file lines 507, 549, 553, 702 and 730) go to whichever unit owns that file, which is likely G70.
- State that the 600 s rubberband limit and the 60 s libvorbis encode limit are reasoned, not measured: neither rubberband nor libvorbis is on the Mac. Record both as one-line assumptions Andrew can overturn, as G67 did for its limits.
- Tell the writer to quote `${TIP}` with braces in zsh. A bare `$T:scripts/...` is read as the zsh `:s` modifier, and git show silently prints the wrong thing.
