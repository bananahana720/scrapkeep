**Why.** Real ffprobe and ffmpeg never return when their input never arrives, as with a FIFO or a stalled pipe. Five tool sites run them, or run ssh, with no time limit. The first is `probeSeconds` in `scripts/brief-check.mjs`: a hung probe there blocks the pre-push `check:briefs` step forever. The second is `runCommand` in `scripts/music/lyria-tune.mjs`, which runs ffmpeg, ssh, scp and gemini-api. The rest are the ffmpeg calls in `lufs_tp` in `sketches/core-loop/tools/ace/package_core_packs.py` and `package_phase_tracks.py`, and in `meter` and `load` in `sketches/core-loop/design-v3/score/check_mix.py`. The three meters also ignore ffmpeg's exit status, so a dead ffmpeg shows up as `ValueError('substring not found')` or `IndexError` and the error never names ffmpeg. `git grep -c -e timeout= -e killSignal` finds 0 limits in all five files today. Measured on the Mac Studio: ffprobe takes 22-40 ms and an ebur128 meter on 240 s of audio about 0.8 s, so a 60 s limit is about 75 times the slowest run (LEAD-401, raised by G64).

**The parts, as the check settles them.** Each site gets its own limit; add no shared helper under `scripts/lib`.

**brief-check.** In `scripts/brief-check.mjs`, add `const PROBE_LIMIT_MS = 60_000;` after `NATIVE_LENGTH_TOL`. Change the signature to `export function probeSeconds(file, { timeout = PROBE_LIMIT_MS } = {})` and pass `{ encoding: "utf8", timeout, killSignal: "SIGKILL" }`. `checkSpec` keeps calling `probeSeconds(full)`, so a hang becomes the existing unchecked row.

**lyria-tune.** In `scripts/music/lyria-tune.mjs`:
- Above `runCommand`, add `COMMAND_LIMIT_MS = 10 * 60_000` and `STAGE3_LIMIT_MS = 60 * 60_000`.
- Change it to `export function runCommand(cmd, args, { timeout = COMMAND_LIMIT_MS, ...options } = {})`, and put `...options, timeout, killSignal: "SIGKILL"` after `maxBuffer`.
- On `res.error?.code === "ETIMEDOUT"`, throw `` `${cmd} ${args.join(" ")} passed its ${timeout / 1000} s limit and was stopped` ``.
- Change the exit text to `exit ${res.status ?? res.signal}`.
- In `runPipeline`, the stage-3 `exec("ssh", ...)` passes `{ env, timeout: STAGE3_LIMIT_MS }`.

**Python.** Add `, check=True, timeout=60` to the ffmpeg call in both `lufs_tp` functions and in `check_mix.meter`, and `, timeout=60` to `check_mix.load`. Nothing is deleted.

**Pin first; each test must be red on the base.**
- `scripts/brief-check.test.mjs`: make a FIFO with `mkfifo` inside a `mkdtempSync` folder. `probeSeconds(fifo, { timeout: 300 })` must return `null` and take between 250 ms and 5 s; the lower bound stops a missing ffprobe from passing at once. On the base the test hangs, so run it from a script under `artifacts/local/` that spawns `node --test` with a 40 s limit. Afterwards run `pkill -f brief-check-probe-` and remove the leftover folder.
- `scripts/ci/lyria-tune.test.mjs`: commit the export alone first. Put a fake `ffmpeg` (`exec sleep 30`) and a fake `ssh` (`echo 'no route to host' >&2; exit 255`) in a scratch folder, and pass `env: { ...process.env, PATH: dir + ":" + process.env.PATH }`; never change `process.env`. The ffmpeg call with `timeout: 300` must throw the limit message within 5 s. The ssh call must throw `ssh pc true failed (exit 255): no route to host`.
- New `scripts/music/python-meters.test.mjs`: run `python3 -I -c <harness>` with a 30 s spawn limit and the fake `ffmpeg` first on PATH. The harness:
  - puts stand-ins for `numpy` and `soundfile` in `sys.modules`;
  - wraps `subprocess.run` to assert `timeout == 60`, then passes `timeout / 200`;
  - calls all four functions and prints `type(e).__name__` and `getattr(e, "cmd", ["?"])[0]` for each.

  With the fake `exec sleep 30`, it must print four `TimeoutExpired ffmpeg` lines. With `cat >/dev/null; exit 1`, it must print four `CalledProcessError ffmpeg` lines.

**Proof searches.** `git grep -c timeout=60` on the three Python files gives 1, 1 and 2. `git grep -c 'killSignal: "SIGKILL"'` gives 1 in each of the two `.mjs` files.

**Leave alone:**
- the excluded `audio-gate.test.mjs`, `model-receipts.mjs`, `sketch-fast.mjs` and `sketch-lint.mjs`;
- `tools-tests.md`, which is frozen;
- `mx` mp3, which runs on a file and cannot block;
- ssh `BatchMode`, because adding it changes behaviour;
- the other untimed Python ffmpeg and rubberband calls, and the Godot or export runs, which go to follow-up leads.

The pull request text names the callers whose error type changes: `level_packs.py` :31, :34 and :40, `gate_cue.py:69` and `overnight.py:146`. It also says the 10 min default covers the ssh in `regenerateRemoteStemHashes`.

Also run `node scripts/ci/format-changed.mjs --base origin/entropy/gate`: the new throw lines and test lines can pass 100 columns. In the Python harness, `lufs_tp` runs `sum(pcm.values()).astype('<f4').tobytes()` before it calls ffmpeg, so with numpy stubbed out the fake values must support `__radd__`, `astype` and `tobytes`. Each new limit test is red on the base and goes in the commit with its fix; that overrides work-order step 3 here.
