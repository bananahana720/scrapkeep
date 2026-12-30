---
name: verify-animation
description: Check a clip or a 3D model in Scrapkeep slowly and from the front, for a hitch where a loop starts again, for parts that pass through each other and for wrong poses. Use after making or changing any animation, rig, model or moving part, and before you call one finished.
---

# Look at an animation the slow way

Set up as in the `verify` skill, step 1.

```
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop
node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop --numbers     no pictures, a few seconds
```

It leaves `slow.mp4`, `slow.jpg`, `seam.jpg` and `seam.json` in `artifacts/local/clip-look/<model>-<clip>/`. Open both pictures. You see its back? Add `--front 0`.

## The two rules

**1. The last picture of a loop is the pose just before the first, never the first pose again.** Otherwise that pose stands for two pictures each time round and the loop catches.

- `holds`: that is this fault. End the clip one picture earlier.
- `jumps`: the last pose does not lead into the first. Mend the curve; do not hide it with a blend.
- `smooth` or `rests`: nothing catches.
- In Godot, a first and a last **key** that are equal are right when the last key lies exactly at the clip's end, because the engine shows that moment once. Go by the word the tool prints, not by comparing keys.
- It only matters for clips the game loops. Many are set to loop in code, so search `src/` for the clip's name; the import settings do not tell you.

**2. Look from the front at a quarter of the speed, not only from the side.** `slow.mp4` does this while the view swings from one side of the front to the other. A side view hides an arm that passes through a chest.

Take the film apart where something looks odd, and zoom in:
`ffmpeg -ss 3 -i slow.mp4 -frames:v 12 -vf "scale=640:-1,tile=4x3" part.jpg`

Look for: limbs, straps and tools passing through the body; feet that slide or sink; a joint that bends the wrong way; a part that pops from one place to another; a hand that lets go of what it holds.

## Then in the game

The tool shows a clip alone, in plain grey light, without blends, without anything the code moves on top, and without the ball. So also see it in play: `node scripts/agent-play.mjs start --yard one_chaser`, or on a PC `node scripts/attack-film.mjs <kind>` for a machine's attack, and look at frames in a row while one clip changes into the next.

Report the word for each looping clip, which pictures you opened, and what passed through what.
