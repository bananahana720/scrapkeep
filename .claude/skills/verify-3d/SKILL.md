---
name: verify-3d
description: Check any 3D thing in Scrapkeep that is not a walking or posing body: weapons, items, deployables, debris, fire, smoke, sparks, lightning, props, places and events. Use after making or changing one, to find what pops in, floats, vanishes, repeats, is the wrong size or ends in a hard cut, and before you call it finished.
---

# Check a thing, an effect or an event

The six rules and the table of kinds are in `docs/DESIGN.md`, "Everything built in 3D". This says how to run its checks. Set up as in the `verify` skill, step 1. For pilots, animals, machines and any clip use `verify-animation`.

Before you build, write down the numbers for your kind from the table, each with its source or the word "estimate". Compare with them at the end.

## 1. Size and footing, seconds, no engine

`node scripts/motion-check.mjs <file.glb>` prints how wide, high and deep the model is at rest and where its lowest point lies. The ball is 2 m across. That is the size in the file: code may scale it, so see it once beside the ball too.

`npm run sketch:lint` reads all models and parks: parts that hang in the air, faces turned inside out, props of the wrong real size (`scripts/prop-real-sizes.json`). For a new texture that must repeat: `python3 tools/tile_check.py` in `sketches/core-loop`; many old ones fail, so look only at yours.

## 2. Film it

| Kind | In the cloud | On a PC, silent and offscreen |
|---|---|---|
| Debris, hits, sparks | `agent-play.mjs start --yard one_chaser --sharp --size 640x360`, then hit it | `dev:console -- run "run 1; wait 60; pick 1; tick 5; spawn chaser; time 0.25; clear hard; wait 200" --drawn --movie <file.avi> --table park` |
| Deployables, items | the same, with the key for it | the same with `active rack <id>; active fire` |
| Events | cannot be called there; the console without pictures shows only the phases | the same with `stage flume; event` (lists them), then `event <id>; wait 900` |
| Fire, smoke, dust | shapes only, never brightness or movement | the same, in a fight and at play distance |
| Places | `agent-play.mjs start --stage 2` | `node scripts/look-walk.mjs` |

The console drawing a whole park needs more memory than the cloud has. Do not try it there.

## 3. Let the film say where to look

`node scripts/film-check.mjs <film> --from 6 --to 12`

It finds what changes from one picture to the next and is calm around it (`pop`), what is there for one picture only (`blink`), and, with a view that stands still, how soon the film plays the same thing again (`REPEATS`). **Open `pops.jpg`**: one row for each, two pictures before, the moment, two after, and the moment up close. Then say for each row what it is:

- A blow, a flash or a new screen: right, as long as it was meant to come at once.
- A piece, a cloud or a sign that is simply gone, or simply there: a fault. Let it grow, fall, sink or fade.
- The sky or a light that changes in one step: a fault.
- `REPEATS` after less than about five seconds on fire, smoke or water: a player will spot it.

It does not see a thing that floats, looks like its neighbour, or is made of the wrong stuff. That is for the eye.

## 4. Look, in the game

Watch a quarter of the speed (`time 0.25`), from the worst angle: from the front, from below, from right beside it, and at play distance. Ask the question of your kind:

- Item, weapon: does it open in steps a hand could follow, does it kick, does it stand on something?
- Debris: does the struck side give way first, do broken parts leave with the blow, do big pieces fall like heavy ones, are no two alike, does every piece come to rest on the ground?
- Fire, smoke, lightning: can you still see every danger and the ball behind it? Does it thin out instead of stopping?
- Place, prop: what holds it up? Where is it worn, and why there?
- Event: do you know it is coming, where the peak is, and what it left behind?

Report which rows of `pops.jpg` were faults, which angles you looked from, and what the cloud could not show. The commit message carries `Looked:` or `Not-looked:` as in `verify`.
