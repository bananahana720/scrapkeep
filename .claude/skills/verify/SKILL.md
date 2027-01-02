---
name: verify
description: Check your own change by playing Scrapkeep offscreen and looking at the pictures, not only by running tests. Use before you call any change to the game, its look, its screens or its sound done, and when asked to run, play, film, screenshot or confirm something in the game.
---

# Verify a change by playing it

Tests say the code runs. They do not say a player sees the right thing. Do both.

More specific skills: `verify-stuck-places` for ground, walls, props and movement; `verify-animation` for clips, pilots and machines; `verify-3d` for items, debris, effects, places and events.

## 1. Get ready

In the cloud, first `export GODOT_BIN=/opt/scrapkeep-toolchain/Godot_v4.7.2-stable_linux.x86_64`. A fresh checkout also needs `npm run worktree:deps` and `node scripts/import-stamp.mjs import` (up to 18 minutes without a stored import; run it in the background).

Write down in one sentence what a player should now see, hear or be able to do, and one thing that would prove you wrong. Look for that.

## 2. Run the checks that need no eyes

`npm run sketch:ready -- --full`, then `npm run sketch:fast -- --base origin/t3/trunk --shuffle`. AGENTS.md lists the rest. A pass with a `SCRIPT ERROR` line in the log is not a pass.

## 3. Play it

The game runs offscreen and time stands still between your commands. The same commands work with and without a graphics card; without one the processor draws with the game's own renderer, which is slow (table below), so run an `act` in the background and let it take its time. It needs a software Vulkan driver; without one the tools stop and say how to get it. A drawn park takes about 9 GB of memory there: run one drawn game at a time and nothing big beside it, or the machine kills it.

```
node scripts/agent-play.mjs start --session look1 --size 960x540
node scripts/agent-play.mjs act --session look1 "tap Space; wait 4"
node scripts/agent-play.mjs act --session look1 --debug "W 1.5; W+Space 0.2; look 40 -5 over 0.6 while W; wait 0.5"
node scripts/agent-play.mjs stop --session look1
```

- Every `act` prints a strip of up to nine pictures, the last picture and a sound file. **Open the pictures with the Read tool each time.** Do not act again on a picture you have not looked at.
- `--debug` prints where the ball is and what is near it.
- Use `wait 4` again until `--debug` says `stage 1 stage`. As long as it says `title`, the ball is not yours yet, even if you already see the park.
- Go straight to the place: `--stage 1` to `--stage 6` starts a run in that park. `--yard one_chaser` starts a flat ground with one machine on it (rows in `sketches/core-loop/src/dev/yard_table.gd`). `--help` has the rest, also for reaching a boss.
- Ground marks, attacks and the ball's feel are quickest to see on `--yard`; ground, props and light need the real park.
- `act --at=x,z,heading,speed "wait 1"` sets the ball down at one place first. It shows the place; it does not prove that a player gets there.
- Always `stop`. Every session gets its own save folder, so a player's real saves are never touched. Use a new session name each time.

## 4. Look properly

- **Before and after.** Play the same commands with the same `--seed` on the trunk (a second worktree, set up as in step 1) and on your change, and put the pictures side by side.
- **The moments that count.** For a motion: start, wind-up, contact, follow-through, end. For a loop: the frames on both sides of the seam. For a fight or a sign: before, during and after, at play distance and at speed (`docs/DESIGN.md`, "Proof").
- **Frames next to each other.** A strip skips most frames. For anything that moves, flashes or appears, take the film apart around that moment and look at frames in a row:
  `ffmpeg -ss 6.2 -i artifacts/local/first-player/look1/play.avi -frames:v 12 -vf "scale=640:-1,tile=4x3" frames.jpg`
  Without a graphics card only every sixth picture is new, so take those: `-vf "select=not(mod(n\,6)),scale=640:-1,tile=4x3" -fps_mode vfr`. That shows 0.2 s steps. `--sharp` draws every picture but took about 18 s for each, so use it for half a second at most, with `--size 640x360`.
- **Numbers.** `trace.csv` in the session folder has the ball's place and speed for every physics step. It shows a stop or a jolt better than any picture.
- **Zoom in.** Cut out the part you changed at full size (`-vf crop=w:h:x:y`). Faults hide at 360 pixels.
- **Another case.** Play one the author did not think of: very fast, standing still, looking up or down, the thing at the edge of the picture, twice in a row, during a fight, at 60 and 120 physics steps where movement changed.
- **Colour is not enough.** Look at a mark once in grey (`-vf format=gray`).

For a whole fight and its screens there is `npm run dev:console -- recipe combat-visual-check`; for one machine's attack `node scripts/attack-film.mjs hooker` (both on a PC; in the cloud play `--yard one_hooker`, or see the machine from the front at a quarter of the speed with `node scripts/attack-film.mjs hooker --front`); for stills along a park's road `node scripts/look-walk.mjs` (in the cloud five minutes to the first picture, then under two for each).

Tools in `sketches/core-loop/tools/` that film one subject, started by hand with Godot's `--script`: `smash_film`, `shot_force_film`, `throw_film`, `ram_capture` (hits), `pilot_liveliness_capture`, `seam_strip_capture`, `posture_sweep`, `warden_states_capture` (movement), `ui_screens_capture`, `ui_capture`, `press_latency_capture` (screens), `flash_capture` (flashes). Look there before you write a new one.

## 5. Something is wrong

Fix it, then do steps 2 to 4 again from the start; the old pictures prove nothing about the new code. After three tries that do not hold, build the piece a different way.

## 6. Report

Say "ready", or ask for a reader, only after `gh pr checks <pull request>` is green; a draft stays a draft. Red or not done: say that instead, with the names it prints, and say which of them are red on the trunk too.

Say what you played, which pictures you opened and what they show, and what you did not check. Hand over a before-and-after picture. If the look changed, the commit message says who looked, on one line: `Looked: <role>, <what, which moments>`, or `Not-looked: <why>`; a role, never a name, because the messages are public. If the work must be judged, give it to a reviewer who did not build it, with the pictures and the commit, not with your opinion.

## What each machine cannot tell you

| | In the cloud, no graphics card | On a PC with a graphics card |
|---|---|---|
| Shapes, places, attacks, screens, wording | yes | yes |
| Danger marks on the ground | yes, on `--yard`. Nobody has compared a crowded park with a graphics card yet | yes |
| Brightness and colour, glow, fine shading, soft edges, dust, water | the same renderer, but at half sharpness with the low graphics setting: enough to see a mistake, not to judge the look. `node scripts/look-walk.mjs` draws in full; `--sharp` does too, except for smooth edges | yes |
| Movement of particles | **no**: they only move when a picture is drawn | yes |
| How long it takes | flat ground: 1 minute to start; park: 6 to 8 minutes until the ball rolls; then about a minute and a half for each second of play. For ground, props and light, look-walk is quicker | seconds |
| How fast the game runs, stutter | **no**, never give frame times | yes, with nothing else on the card: `npm run sketch:frametime` |
| Sound | the sound file can be measured, nobody has heard it | the same; never play it through the speakers |
| How it feels in the hand | no | no: a person has to say |

If the change is about something the cloud cannot show, say so in the report and leave that check open for the PC. Do not call it done.

On a PC the game must not open a window or make a sound, and drawn runs wait in the machine's queue by themselves. Pictures and films stay in `artifacts/local/`, never in a commit: the repository is public.
