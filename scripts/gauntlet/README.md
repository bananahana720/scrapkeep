# Gauntlet loop

Each lane is one part of the game (rolling, hits, World 1, bosses, hordes, UI, World 2, World 3, the pilot). The bar for a lane is real footage from a shipped game. A builder improves the lane, a separate judge with fresh context compares our footage with the bar and with our previous build, blind, and names the biggest gap. The loop repeats until a judge picks ours over the bar. Every change that beats the previous build ships to `main`.

Lanes, their fixed capture scripts and their bars live in [lanes.json](lanes.json). Reference packs live outside the repo in `~/scratch/gauntlet/refs/<lane>/r1..r3/`, each with `clip.mp4`, `strip.png`, `sheet.png`, `frames/f1..f6.png` and a `bar.json` that says what the clip shows.

## Eyes

All footage, ours and the bar, uses one frame: 1280x720 at 30 fps.

```bash
node scripts/gauntlet/eyes.mjs lanes                          # what each lane is judged on
node scripts/gauntlet/eyes.mjs lane roll --out <dir>          # film the lane on this tree
node scripts/gauntlet/eyes.mjs lane roll --out <dir> --ref main   # film it at another commit
node scripts/gauntlet/eyes.mjs capture --script "<dev cmds>" --out <dir>   # film anything
```

A capture renders offscreen (gamescope headless on Linux), so no window opens. The clip runs from the first `mark <label>` to `mark end`. Lane scripts film at real speed, like every bar clip, so a `time` command in a lane script is refused: slow motion shows detail a player never sees. Look at `strip.png` (8 frames over time) first, then `sheet.png` and the full-size `frames/`. Pull more frames from `clip.mp4` with ffmpeg when motion matters.

Scripted runs and films default to `--fps 30` with the same boot sequence and simulation clock. At 90 Hz each `wait` frame advances three physics ticks. That is about four times the old headless pace of 0.76 ticks per frame, which varied with load. Use `tick` to count physics ticks directly.

To play by hand, open a drawn session and send turns to it:

```bash
node scripts/dev-console.mjs serve --drawn --session me
node scripts/dev-console.mjs send "run 1; wait 90; pick 1; press forward; press boost; wait 60; shot look1" --session me
node scripts/dev-console.mjs stop --session me
```

`press <action> [strength]`, `release [action|all]`, `hold <action> <frames>` and `mouse <dx> <dy>` drive the ball through the real input path (`forward`, `back`, `left`, `right`, `look_left`, `look_right`, `jump`, `boost`, `fire`, `harpoon`, `winch`, `haul`, `interact`). `help` lists every dev command (stages, spawns, cameras, warps, time, stills).

## Builder protocol

1. Read the lane in `lanes.json`, look at every bar pack, and film the lane on your tree.
2. Name the single biggest visible gap you can close in one small, safe change.
3. Make the change. Follow AGENTS.md: momentum is sacred, colour always pairs with a shape, data rows over map switches, narrow public methods, reset new static state.
4. Keep the frame budget at 60 FPS at 1080p on the dev box, main thread p99 at most 10 ms and GPU p99 at most 7 ms in the densest fight. Profile under the lock below with `node scripts/dev-console.mjs run "<fight commands>; perf 30; quit" --drawn --live --size 1920x1080`. The `perf-budget` recipe also uses `--live` by default. This keeps player timing, threaded builds and warm-ups enabled. Movies and fixed-rate replays cannot use `--live`.
5. Run the focused tests for what you touched, `npm run sketch:lint`, and `npm run sketch:fast -- --base main --width 3`.
6. Film the lane again and compare it with your first capture and the bar yourself. Iterate until it is clearly better.
7. Commit on your lane branch and end the turn with the report the coordinator asked for.

Ship assets you made or CC0 assets only. Never copy anything from the bar footage: borrow what it teaches, not what it contains.

## Judge protocol

A judge gets packs with an `X` and a `Y` side and no other context. It opens `pair.png`, then both sides' `strip.png`, `sheet.png`, `frames/` and `clip.mp4`, and answers for each pack: which side is better on the lane's criteria (no ties), how sure it is, and the single biggest visible gap of the losing side, then up to three more. A judge reads only the pack folders it was given.

## Running a round

The coordinator runs each round with `round.mjs`. State lives in `~/scratch/gauntlet/`.

```bash
node scripts/gauntlet/round.mjs prepare --lane roll --branch gauntlet/roll --summary '<one line>'
node scripts/gauntlet/round.mjs verdict --lane roll --round 3 --json '<judge JSON>'
node scripts/gauntlet/round.mjs ship --lane roll --round 3
node scripts/gauntlet/round.mjs film --lane roll [--ref <commit>]
```

`prepare` merges the lane branch onto `main` as a probe commit (kept at `refs/gauntlet/<lane>/<round>`), films the probe and `main`, and seals two packs: the probe against a bar clip, and the probe against `main`. The judge therefore compares exactly what shipping would change. If the branch conflicts with `main`, `prepare` refuses and the builder merges `main` first. `ship` fast-forwards `main` to the judged probe; if `main` moved since then, it merges the judged branch commit instead. Films are cached by the game folder's git tree, the lane script and the capture tooling: the filmed commit's `scripts/dev-console.mjs` and `scripts/lib/godot-runtime.mjs`, plus this folder's `eyes.mjs`. Other tooling commits reuse films, and a change to how films are captured re-films both sides, so a judge never compares footage from two capture setups. Films run in a pool of three persistent worktrees under `artifacts/local/gauntlet-film/`; when all three are busy, a film waits for one to free up, and gives up only after an hour in which no tree changes hands. A tree stays held until its prepare and every process the prepare started have exited, so stop a prepare by its whole process group (`kill -- -<pid>`, which works when the prepare was started with `setsid`); git locks left by a killed checkout are cleared when the next film takes the tree. Each tree keeps its own Godot import, so a new commit re-imports only what changed, and filming never touches the main checkout.

## Live board

`node scripts/gauntlet/page.mjs render` writes `~/scratch/gauntlet/live/index.html`: one card per lane with three looping clips (the bar clip, main before the round, and the round's build, which are the three the judge compared), the lane's newest status, and the list of ships. Each lane card shows its newest status, round, ship or bar check. A lane that records events but has no film in `lanes.json`, such as a lane that fixes tests, gets a text-only card. Record a status with `page.mjs record --json '{"lane":"<key>","kind":"status","text":"..."}'`. When fresh judges re-check a bar win, record the result with `{"lane":"<key>","kind":"bar-check","round":"<n>","held":false,"votes":"1 of 3 judges"}`; `held` must be `true` or `false`, and the newest check of a round decides whether its bar win counts. `page.mjs record`, `round.mjs verdict` and `round.mjs ship` all render the board afterwards. Board runs take turns under `live/.lock`, so a render started while another runs waits for it.

The page carries its own media because T3 Code shows a local HTML file through a link that serves only that one file. Each clip is cut once to a 480-pixel preview, cached in `live/previews/`, and embedded; the first render encodes every clip (about 40 seconds), later renders only new ones, and changing the preview settings re-encodes them all. Previews that no card uses any more are pruned. A T3 link is tied to the file's inode and expires about an hour after it is opened, so the board is rewritten in place and left alone when nothing on the page changed. An open view checks every 15 seconds, reloads only when the board changed, and keeps its scroll position across the reload. When its link expires, the page says so; open the board again from a fresh link in the chat.

## Sharing one machine

All lanes build, film and test on the same PC, so absolute frame times taken during a loop are not valid. Run every profiling job under the machine-wide perf lock, so only one profiles at a time:

```bash
flock /tmp/scrapkeep-gpu-perf.lock <profiling command>
```

Every film (`eyes.mjs lane` and `eyes.mjs capture`) takes a shared hold on the same lock, so a film never starts during a reading. At most four films run at once on a machine: each film first takes one of four film slots (`/tmp/scrapkeep-film-slot-<n>.lock`) and waits up to two hours for one to free up, so the films that queue behind a reading cannot all start together and starve the machine of memory. Linux keeps granting shared holds while a reading waits for the lock, so on Linux a film first waits out the readings queued before it arrived, and a reading queued after the film waits for it: both take turns in arrival order. Run any film you drive yourself, such as a scripted `dev-console.mjs` movie, through `node scripts/gauntlet/eyes.mjs hold -- <command>` rather than a bare `flock --shared`, so it queues the same way. A film gives up after two hours of waiting rather than hang. `round.mjs prepare` waits out the queue before it takes a film tree, so a tree waits at most for the one reading already running, never for the whole queue. If you film inside your own locked reading, pass `--no-perf-lock`, or the film waits on your own lock until it gives up; such a film also skips the film slots, since nothing else runs during a reading. On macOS, where there is no `flock`, the shared hold goes through Perl on the same lock file, and a film cannot see a queued reading.

Measure performance as an interleaved A/B on the same capture script: main, branch, main, branch. Report the branch-minus-main change in main-thread p99 and GPU p99. A branch passes when neither p99 is more than 10% worse than main in the same window. Score each side as the mean of its per-run p99 readings; frames pooled across runs let one disturbed run dominate. When a series misses by a small margin, run one more full series and decide on the mean over every run. Never take a reading while your own sweep or film is running. Test sweeps queue for the two shared `sketch:smoke` slots and take free slots in arrival order; the queue is expected, and the coordinator films and judges a round while its sweep waits.
