---
name: verify-animation
description: Check a clip or a 3D model in Scrapkeep slowly and from the front, for a hitch where a loop starts again, for parts that pass through each other and for wrong poses. Use after making or changing any animation, rig, model or moving part, and before you call one finished.
---

# Check a movement, then look at it the slow way

Set up as in the `verify` skill, step 1.

## First the check

```
node scripts/motion-check.mjs sketches/core-loop/assets/models/pilot_kest_anim.glb unlock     seconds, no engine
```

It reads the model file and names the clip, the moment and the part: `LIMIT` a joint past what it can do, `SPEED` and `SNAP` a joint that jumps, `THROUGH` a part inside another, `SLIP` a foot that slides while it stands, `GRIP` a hand that leaves what it holds, `LOOP` a catch where a loop starts again. It also prints speed, steps a second and stride of a walk, and when shoulder, elbow and wrist move fastest. "Moves all at once" is no fault, but it looks stiff: let the heavy part lead and the loose ones follow.

- The limits stand in `scripts/motion-limits.json`. The file knows people and four-legged animals. A machine needs a row of its own, from its own hinges and weight. Never widen a limit to get a pass; a clip that truly needs more gets its own row and a reason in the pull request.
- `--against motion.json` compares a clip with numbers measured on a real one.
- `scripts/motion-assets.test.mjs` runs it over the whole game. What was wrong before the check came is listed in `scripts/motion-known.json`; take a row out when you mend it.
- It sees the clip as the file has it. What code moves in the game (most machines, gait, aiming) it cannot see: film that.

## Then the pictures

```
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop --numbers     no pictures, a few seconds
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb smash --at 0,0.1,0.18,0.3,0.6
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb smash --every     every key, from the front, its left and its right
node scripts/attack-film.mjs hooker --front      a machine that moves by code, in the game: about four minutes in the cloud
```

The first leaves `slow.mp4`, `slow.jpg`, `keys.jpg`, `seam.jpg` and `seam.json` in `artifacts/local/clip-look/<model>-<clip>/`. `--every` leaves `every-1.jpg` and so on, 24 keys each, instead. Open every picture. You see its back? Add `--front 0`.

## The three rules

They come from `docs/DESIGN.md`, "Animation" and "Proof"; it wins where the two differ.

**1. The last picture of a loop is the pose just before the first, never the first pose again.** Otherwise that pose stands for two pictures each time round and the loop catches.

- `holds`: that is this fault. End the clip one picture earlier.
- `jumps`: the last pose does not lead into the first. Mend the curve; do not hide it with a blend.
- `smooth` or `rests`: nothing catches.
- In Godot, a first and a last **key** that are equal are right when the last key lies exactly at the clip's end, because the engine shows that moment once. Go by the word the tool prints, not by comparing keys.
- It only matters for clips the game loops. Many are set to loop in code, so search `src/` for the clip's name; the import settings do not tell you. `tests/rig_loop_seam_test.gd` finds and measures them all, and is red when a new script sets a clip to loop.
- Loops that are no clips (shaders with `fract(TIME)`, `fposmod` in code, frame lists) have no test. Look at the frames on both sides of the new start: what jumps back must be invisible at that moment, or land exactly where it began. A list of N frames shows 0 to N-1.

**2. Look from the front at a quarter of the speed, not only from the side.** `slow.mp4` does this while the view swings from one side of the front to the other. A side view hides an arm that passes through a chest.

**3. Look at the moments that count.** For a move: start, wind-up, contact, follow-through, end, given to `--at`, seen in `keys.jpg` from the front, three-quarters and the side. Read the times off `slow.jpg` first; evenly spread ones miss the contact. For a loop: the pictures on both sides of the seam, `seam.jpg`.

Take the film apart where something looks odd, and zoom in:
`ffmpeg -ss 3 -i slow.mp4 -frames:v 12 -vf "scale=640:-1,tile=4x3" part.jpg`

Look for: limbs, straps and tools passing through the body; feet that slide or sink; a joint that bends the wrong way; a part that pops from one place to another; a hand that lets go of what it holds.

## Then in the game

The tool shows a clip alone, in plain grey light, without blends, without anything the code moves on top, and without the ball. So also see it in play: `node scripts/agent-play.mjs start --yard one_chaser`, or on a PC `node scripts/attack-film.mjs <kind>` for a machine's attack, and look at frames in a row while one clip changes into the next.

Report the word for each looping clip, which moments you looked at, and what passed through what. Put it in the commit message too, on one line: `Looked: <role>, <what, which moments>`, or `Not-looked: <why>`. A role such as "author" or "fresh reviewer", never a name: the messages are public.
