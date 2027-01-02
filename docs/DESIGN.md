# Design principles

How Scrapkeep moves, reads, looks and sounds, and how to prove it. Read this before you change anything a player can see, hear or feel. Why the game exists is in [PRODUCT.md](PRODUCT.md).

## The ball

**Momentum is sacred.** The machine gives way, never the ball.

- Never slow, stop, steer, hold or place a rolling or turning ball. Press a slow or stopped ball harder instead.
- Never touch the player's camera aim. The picture may kick or lean; where a shot lands may not move.
- One blow is one event: picture, lens, pad, light and sound start on its own physics tick, and each channel gets one call. `contact_hold.gd` alone says how long a machine stands, every comfort slider works in a straight line down to nothing (the pad stays still below what a hand can feel), and `tools/impact_trace.gd` prints it all in milliseconds.
- A fixed solid lower than the ball lies flush (at most 0.10 m proud), or leaves the ball at least 95 % of its speed, or gives way. Even a low upright edge throws a fast ball up, so give it a run-out that ends under the floor.
- What you touch is what you see: a solid is at most 0.4 m from its drawing.
- Speed is never the mistake. A hazard that moves along with the player must be fair at full speed.
- An early press is forgiven, not punished, as long as the ball itself is left alone.

Checked in part by `world_momentum_test.gd`, `ball_never_held_test.gd` and `camera_aim_rest_test.gd`. They do not cover every machine or map, so a pass does not prove a new thing safe. A new force on the ball must be added to the first one.

## The park as a table

A park plays like a pinball table on top of the fight. Every park with rows in `table_shots.json` is one; the dial `park.table` turns it off.

- **Shot:** five to ten places the park already has. A wide park has more, so that from almost every shot two others lie near enough for its chain. The ball makes one by going through it at 16 m/s or more, faster than a ball rolls by itself on the flat, and so does a machine that is thrown through it. The mouth is 12 m wide. A light is a ring of cream arrow heads while the shot is open and a closed teal band once it is made. Four lamps on posts stand round it, seen from afar, and drop like drop targets. Amber stays the goal's.
- **Chain:** each different shot within 15 s raises the chain by one, up to x5. Every open gate says so: one teal lamp burns under its rail for each step, and the rail gets shorter as the time of the chain, the mode or the peak runs out. The same shot again adds no step. A machine beaten gives the chain a second back. Its time stands still while a geyser or another thrower of the park carries the ball. While a mode or a peak runs the chain holds.
- **Mode, then peak:** a chain of three starts a mode and calls the horde, from where the ball rolls to. The player chooses when. It cuts the rest after the last horde short, unless the ball was badly hurt. One that can not come yet comes as soon as it can while the mode runs. Where no open shot lies within 150 m, the clock brings the next horde as soon as in a park without shots. Six machines beaten in it start the peak. Its piece then waits at one open shot, the farthest within 200 m of the ball, or the nearest when all lie farther, and opened again if it was made, under a pillar of cream light that shows faintly through the cliffs from 60 m on. The ball, or a machine thrown through, fetches it in the 30 s of the peak: fight on for the pot, or leave for the piece. A piece nobody fetches is offered again while the player stays in the park: the shots hold the same pieces again, for the next chain of three. Each has its own time, and its end lights every shot again.
- **A horde has a shape:** two packs come one after the other, then nobody new comes while the player clears the rest, and then the peak lands as two packs at once, marked 3 s ahead. Only what the player does brings the peak: few are left near the ball, or the ball rolls 150 m on, or the table comes to its own peak. No clock counts in the let-up while there is a target: with no machine of a pack within 50 m for 3 s the next group comes, and lands 36 to 44 m from where the ball will be. Where the park is too full for both packs, the second follows the first. A ball that stays and clears nobody sees that horde end without its peak. After the peak the horde refills pack by pack until it is spent. By a beacon the groups stay small, as the park's limit asks.
- **The breather starts where the fight ends:** it counts from the moment no machine of a pack is within 50 m, no strike is on, none is on its way and the ball took its last blow, and the next group sets out as it ends. Machines the ball left behind do not make it longer. A gate, a beacon, a crew or a Warden stops that clock.
- **Music:** the band plays the same table. The mode is its build: each machine beaten brings the tune up, and the last three tighten it. The peak is the drop. A peak that pays ends in a cadence, then the park's own tune returns. A Warden, a champion or a mini-boss takes the band over at any point. The third world's drops stand on a hardstyle kick that the game makes itself, on the tune's own beat and note.
- **Bank it or risk it:** the chain is what the player risks. What the machines beaten in it are worth, more for each step, goes into its pot. Over every made shot hangs a cream cog with a dark rim, wider with the pot. The ball that goes through a made shot at speed banks the pot, and the chain starts again from there with one step: the mode or peak and the moves stay. A blow that hurts takes the pot and leaves the shots, and the cogs fall. The player looks at the ball, so smaller brass cogs also burst off it to both sides and behind, never ahead, and the phrase comes down note after note; one that armour stops takes nothing. So a full pot pulls the ball home and high steps pull it on. As it banks, a line of brass cogs comes down into the ball from the side, clear of the way ahead, and the phrase lands on all its notes at once. The more steps, the fuller a pot must be before it can be banked: until then its cog is dark iron with a teal rim. So a ball that crosses a made shot in a fight rarely gives high steps away for one machine. A machine thrown through a made shot banks nothing, nor does a ball that a geyser or another launcher has thrown.
- **Pay:** a chain also pays its pot when it ends. Each shot adds pay of its own, more for each step, and the next machine beaten in the chain claims it. The first two pieces fetched in a park are for the build. The player chooses it: every open shot shows another piece over its sign, and the peak brings the one of the shot that closed the chain of three. All of them grow when the next shot decides, and the chosen one hangs alone while the mode runs. Shots without a machine beaten pay nothing, so nobody circles an empty park. The one exception: a machine thrown through a shot makes it pay double and at once. Every shot of a park made once hangs one more part at the way out; a run that is continued makes them again. Taking the part at the way out pays the running chain.
- **Moves (first park so far):** the ball's own moves add steps to the same chain, each kind once: a flight of 1.25 s or more that lands with its speed, a near miss, a ride along a steep bank, a launch off a wall, a hook swing, a slam that launches. All need 16 m/s, and a move keeps the chain for 15 s as a shot does. Moves carry and shots pay: without a shot they bring no pay, and they never start a mode. A poor landing takes the moves and leaves the pot; a blow that hurts takes both. The shots and the ball's roll stay. A throw on the beat spends them: so many machines, counted over the whole throw, fly on nearly as hard as the first and may hit others in turn. So style buys reach, which still has to be aimed, and no harder blow. The mark on the machine in hand wears a teal arrow head for each. No way on ever asks for a move.
- **A throw hits what it goes for:** the press that throws fires nothing for 0.3 s, and held for longer it counts as a press of the gun. A second press fires at once. A throw by another move leaves the gun and its charge alone. The throw goes to where a walking machine will be, and picks none behind a wall or a step.
- **Each pilot throws their own way,** on top of the same ram and press. Sable: straight through the row. Rivet: on the beat it skips from machine to machine. Cannon: over the front row, down on the one looked at. Kest: the next shot bursts what flies, there and then; on the beat each takes up to six within 7 m, off it two, never the same one twice nor one that rings before the ball, and close to the ball with jump held it lifts Kest as any own blast does. The ring stays on the flying machine until then. Tarn: thrown on the beat, the first machine flies back after its first hit, or when it has run out. A ring on the ground shows where it comes down, half-way between the ball's own way and where the throw struck. Within 4 m of it when the ring has closed, Tarn has the machine again for the next throw; who is not there has lost it, and so has who touches it farther off. It does not come back through a wall. After three returns it is worn out. Tally: thrown on the beat, the first machine plants a beacon where it strikes, or where it has run out, and flies on. The beacon leads in what stands within 16 m, hurting nobody, and stays 4 s. Roll over it and the ball is thrown on along its own way; those within 8 m then ring as if it had rammed them, as many as it can carry. Early finds few of them there, a turn round it finds all.
- **Groups come where the ball can roll:** a group is set down no more than 10 m above the ground under the ball, if any place near it allows that. Camps and the groups round a beacon have places of their own, and the first groups of a called horde come from its one side wherever there is room.
- **Wrecked camps choose who comes:** a camp the player wrecks sends no more machines of its kind. Groups that can still bring two or more come in its place, so good play never empties the road. A group of which nobody may come now, for a camp or for a limit on big machines, holds up no other. An elite group held up this way comes later.
- A shot never touches the ball or the camera, no danger stands on one, and none lies so close to the Warden's ring that a ball rolls on into it: his fight stops the hordes.

`table_shots.json` names each park's shots, `park_shots_test.gd` checks them: all there, of two kinds or more, three of them close enough for one chain.

## The throw

Ram a machine, then throw it where you look. What the player must read each time is the crowd and the clock.

- **Carry:** the ball takes up to three: the one it rammed, and others that it rams or that break within 20 m ahead. One rides before the ball, the others beside it, and each wears the mark. With each one more the time is shorter, and a beat is always left in it.
- **On the beat** all of them fly and go through what they meet. They spread, each at a machine of its own, but as many as it takes go for a tough one. Two or three together break armour that one alone only scratches. So a quick throw is for the crowd and a full load is for the heavy one.
- **Off the beat** the first one flies and stops in what it meets, and the others roll off. A press counts as on the beat only if none came in the 0.2 s before it: hammering a key is no timing.
- Who never presses still gets something: what the ball carried rolls aside and hits what stands there. But it breaks fewer machines than a throw does.

The dial `beat.load` at 1 takes the load out. `machine_load_test.gd` holds these rules, `load_proof.gd` plays four kinds of player against each other.

## Danger

- Nothing hides a danger, not even its own warning. The warning comes early enough to act on and tells the truth: a ring is full when the blow lands.
- A blow reaches no further than its mark. `node scripts/ball-harm.mjs` lists everything that can hurt the ball, how it shows and for how long. `npm run sketch:lint` turns red for a blow without a row there (L81).
- No danger mark lies on the path the player should take.
- A mark lies on the ground and never on who stands in it: machines, pilots, the ball and loose scrap keep their own colours (`body_pixels_test`). Posts and logs take it.
- A machine outside the picture calls before it strikes.
- A blow may wait for the beat of the music that is playing. Its warning then runs longer, never shorter, and still ends exactly with the blow.
- Each of the first three bosses has one big blow. It costs the most, warns about a second longer than the same blow without its weight, and comes at most once in four. Its mark has a second rim and a deep gong sounds. No other mark or sound may look or sound like it.
- One sign means the same thing on every machine, and it sits on the thing itself.

## Signs and words

Order of carriers: shape, motion, colour, spatial sound, then words. A sign is an object somebody in this world made and bolted on.

| Colour | Means | Never |
|---|---|---|
| Red | danger | decoration, rewards, the player's own effects |
| Amber | the goal | anything else |
| Cream | usable, or hit here, such as a lit shot | danger |
| Teal | mine | enemies |

- Colour never works alone. Every colour has a shape beside it that says the same.
- Older code still uses amber for other things. Do not add to it, and correct it where you are working anyway.
- `npm run sketch:lint` counts red outside attack code, and every amber, per file (L78). A new one says in a comment what it warns of (`danger: <what hits the player>`) or shows (`goal: <what it points at>`). If you can't write that line honestly, take another colour.
- A key hint shows what the key does right now. No hint for a key that does nothing, and no goal sign once the goal is paid.
- Say what to do or what it does, not what it is called: "COOL THE BALL", "Repairs your ball".
- At most five moving messages at once. Nothing talks over a fight.
- Signs at the screen's edge and signs that depend on distance use separate thresholds to appear and to vanish, so they never flicker.
- Captions are at least `WordBudget.CAPTION_MIN_PX` in the 900-line layout. Plain player language, no internal names and no command-line flags.

The full screen rules, with their sources, checks and gaps, are P1 to P12 in [principles.json](../sketches/core-loop/design-v3/ui-audit/principles.json). Change a screen rule there, not here. `npm run sketch:ui-audit` reads that file.

## Look

- Weathered, physically based materials under grounded light. Study photographs of the real thing first, then compare your render with them side by side.
- **Fine detail comes from two small shared tiles, not from new scans and not from noise worked out per pixel.** A shader includes `surface_wear.gdshaderinc`, says what stuff it is, and takes grain, stains, chips and roughness from there (`park_prop.gdshader` shows how). `tools/wear_maps.py` bakes the tiles. Their mean is level, so a surface keeps its brightness and dangers stay readable. Each stuff wears in its own way: iron chips at edges, wood has grain and goes grey, rubber never rusts. Roughness has to change with the wear, or light shows none of it.
- **A machine wears paint that lies on its model, never on the world**, or the pattern slides over it when it rolls. `Palette.machine_grain` gives any plain paint the two ready-made tiles `coat_tint.png` and `coat_relief.png`; a machine with a shader of its own uses `worn_paint.gd`. Eyes, lamps, light strips and warning marks stay unworn. No machine gets a texture of its own for wear, except what fills the picture (two lines below).
- **Drawn depth is for walls that are seen close and are deep in truth: rock beds, spalled concrete.** `surface_depth.gdshaderinc` carves only inward from the true face, in full to 10 m, gone at 20 m, off on low. Never on ground the ball rolls on, nor on steel: a rivet looked the same without it. A new wall earns it only if the difference shows at play distance.
- **A skin of its own only for what fills the picture, such as a boss.** Its relief is baked from a detailed copy onto UV at 2048 pixels, openness and edges at 1024 (`baked_enamel.gdshader`, `dw_eye_drum_skin.py`). Less reads blurry from close by and looks worse than none. Grain, chips and rust still come from the shared tiles. Every state of the thing shares the one skin, its broken model too.
- From the chase camera a pixel covers about a centimetre, so put the work into marks of 3 to 30 cm.
- Form follows play: a pilot, tool or enemy looks like what it does.
- Pilots are one cast. Sable and Rivet set the measure, and every pilot keeps to it: the same seat, joints and clip names; a large head, a short body, short bent legs, bent elbows and both hands on the controls at rest; round wet eyes with lids; fur in clumps, worn cloth, leather and metal from the same recipes (`tools/blender/pilots/`).
- A pilot's animal reads from its outline at 20 metres, by at most three marks. The marks differ between pilots: no two share an ear shape, a tail or a head shape. Colour helps, but never carries it alone.
- A pilot's body moves in order: hips, chest, head, then arms, then whatever hangs loose. The eyes stay level while the body turns. No joint bends past what its animal and a seated worker could do.
- Small fakes are noticed, even one tree in the background. No grey boxes, floating props, hard seams or flicker.
- A big thing between the camera and the ball gives up its surface, not the ball's place and not the camera's.

## Everything built in 3D

Six rules for every model, effect, place and event, not only for what walks.

1. **Study the real thing first.** How it works, not only how it looks: what drives it, what carries it, what gives first.
2. **Set numbers before you build:** size beside the ball (2 m across), weight, speed, timing. A number has a source, or it says "estimate".
3. **Set limits:** what it can never do, such as bend past a hinge.
4. **Respect contact.** What touches the world grips it, dents it or gets pushed by it. The rolling ball is the exception: it is never gripped, held or slowed. There the other thing gives way.
5. **Nothing moves all at once.** In a movement of its own the heavy part leads and the light ones follow. In a hit the struck side gives way first, in the very next picture, and the rest is carried after it. Parts that break off leave with the blow, not after it: five fresh viewers mostly found a machine whose parts left late lighter, and one that folds against the ball heavier than one that stands still. What still hangs on, such as a torn plate or a cable, swings late and settles last (from films of real crashes, not tested here). A warning and its blow stay on time.
6. **Check, then look.** First the automatic check, then a slow look from the worst angle, in the game.

| Kind | Numbers and limits to set | Faults to catch | Check | Look |
|---|---|---|---|---|
| Pilots and animals | joint limits, steps a second, stride, lean | feet that slide, joints that snap or bend the wrong way, parts inside each other | `motion-check` | `clip-look --every` |
| Machines and bosses | hinge range, wheel speed against ground speed, weight shift | wheels that skid, parts that pass through each other | `motion-check` with a row of its own, `enemy_gait_test` | `attack-film --front` |
| Weapons, items, deployables | real size, recoil, time to open | popping in, floating, the wrong size beside the ball | size line of `motion-check`, `film-check` | console: `active` |
| Breaking and debris | weight of a piece, fall speed, where it splits | pieces that float, vanish in view or all look alike | `film-check` | a `--yard` fight, console: `clear hard` |
| Fire, smoke, sparks, lightning | rise speed, lifetime, brightness | repeats you can spot, a danger hidden behind it, a hard end | `film-check`, `own_fx_cover_test`, `flash_rate_measure_test` | in a fight, at play distance, on a PC |
| Places and props | size beside the ball, wear, what holds it up | floating props, stretched textures, repeats | `sketch:lint` (sizes, parts that hang in the air), `park_props_test`, `tile_check.py` | `look-walk` |
| Events | build-up, peak, aftermath | a danger without a warning, a hard cut at the end | `film-check`, `warning_*_test` | console: `event` |

How to run each one is in the skill `verify-3d`. A check names where to look; it never replaces the look. A piece or an effect that must go for speed's sake sinks, fades or leaves while nobody looks at it. A piece comes to rest on the real points of its mesh: on the corner of its bounding box it hovers.

## Animation

- **A loop never shows the same pose twice in a row.** Its last displayed frame is the pose just before the first one. If both are the same, that pose plays for two frames on every pass and the loop hitches.
  - Frame lists (flipbooks, films, GIFs, baked poses): leave out the closing copy. A cycle of N frames shows frames 0 to N−1.
  - Godot clips on a time axis: keep the closing key at `length`, equal to the key at 0. Time wraps there, so it is one moment and not two frames, and without it the motion jumps. `rig_loop_seam_test.gd` needs this key. Do not delete it to satisfy the rule above.
  - Speed must carry across the seam too, not only the pose.
- **Check every clip from the front at 0.25× speed, not just from the side.** Then turn the view slowly while it plays. Parts that cut through each other hide from the side and show at once from the front.
- `node scripts/motion-check.mjs <model>` comes before the look. A finding is mended, or its limit gets a reason in the pull request.
- An attack's drawing and its blow land together. Do not shorten the player's time to react to make a clip fit.

## Sound

- Every action answers with sound, and no fact arrives by sound alone.
- A warning is made clear by its character, not by being louder than the ball's own blow. You can tell who is attacking.
- Sounds that repeat may vary. Warnings, rewards and tuned sounds never do, because their exact sound is the message.
- The music keeps its room. The chosen tracks stand.
- Each world has its own musical character, not a variation of the first world's. World by world the stakes and the intensity rise. The common ground is jazzy electro you could dance to.
- Every harder phase of a boss answers in the music: a build, a drop you feel, then more energy than before. A hollow, thin or missing drop is a fault.
- Fit a take to the tempo by resampling. Time-stretching and stereo widening were tried and rejected by ear: both made it hollow.
- Numbers find faults in music, they do not choose it. The owner picks by ear, from takes without names.

## Speed

- On the reference PC (RTX 4080, nothing else on the GPU) 99 % of frames take at most 12.5 ms, and none takes more than 16.7 ms. The default of `npm run sketch:frametime` is looser (16.7 ms at p99), so pass `--p99=12.5 --hitch=16.7` when you judge against this.
- Physics runs at 90 Hz. Behaviour is the same at 60, 90 and 120.
- If something must be loaded, a slightly longer start beats a freeze in a fight.

## Proof

Anything visual or about play is checked with your eyes, on rendered frames of the running game. A passing test, a code reading or one flattering still is not proof.

1. **Play it** in a park the player really gets (`--table=park`). Without that option a test may load an old map.
2. **Take keyframes.** For a motion: start, wind-up, contact, follow-through, end. For a loop: the frames on both sides of the seam. For a fight or a sign: before, during and after, at play distance and at speed.
3. **Look at frames back to back** for flicker, popping and strange movement, then zoom in.
4. **Look at 3D work from the front, the side and three-quarters**, and the front at 0.25× speed.
5. **Compare** with the state before, from the same place, and with the reference.
6. **Hand it to a reviewer who did not build it**, without telling them what they should see.

Report what you looked at and what you did not. If you could not render, say "not checked by eye" and do not call it done.

Start with `npm run dev:console -- recipe combat-visual-check` for fights and the display, and `npm run gauntlet:eyes -- lane roll --out artifacts/local/roll` for movement.
