---
name: pick-game-skill
description: Choose which outside game-development skill (router, godot, disciplines, genres, workflows) helps with a piece of Scrapkeep work, and see where Scrapkeep's own rules replace what it says. Use before game work on movement, combat, bosses, looks, animation, sound, speed, saves, menus or parks.
---

# Which game skill fits, and where our rules win

The skills come from the public collection `gamedev-skills/awesome-gamedev-agent-skills` (Apache-2.0). They are advice from outside. `AGENTS.md` and `docs/` win wherever the two differ.

They start with the router, `router:router` (`gamedev:router` in the all-in-one plugin). It knows game engines, not this game, so use this table to choose. Open one skill, two at most: each costs about 2,000 to 3,500 tokens.

| Work | Open | Then check with |
|---|---|---|
| Ball, collisions, things passing through each other | `godot-physics`, `physics-tuning` | momentum tests in `docs/DESIGN.md` |
| Hits, impact, flash, shake | `game-feel` | `verify-3d` |
| Bosses and enemies: choosing, sensing, moving | `game-ai`, `ai-behavior-trees-utility-ai` | `docs/DESIGN.md`, "Danger" |
| Clips, blends, tweens | `godot-animation` | `verify-animation` |
| Light, fire, smoke, materials | `game-visuals`, `godot-shaders` | `verify-3d` |
| Camera | `camera-systems` | `camera_aim_rest_test.gd` |
| Sound and music mix | `audio-design`, `godot-audio` | `docs/DESIGN.md`, "Sound" |
| Frame time | `performance-optimization` | `npm run sketch:frametime` on the PC |
| Saves | `save-systems` | `docs/SECURITY.md` |
| HUD, menus, controller | `game-ui-ux`, `godot-ui-control`, `input-systems` | `npm run sketch:ui-audit` |
| Parks and what they hold | `level-design`, `procedural-gen` | `verify-stuck-places` |
| Runs, seeds, unlocks | `roguelike` | `docs/PRODUCT.md` |
| A rough try of one idea | `prototype-fast` | somebody who did not build it plays it |
| Play, mend the weakest thing, play again | `game-loop`, at most 3 passes | `verify` |
| Export | `godot-export` | the export scripts here |

## Where our rule replaces theirs

- **Version.** They are written for Godot 4.8. The game runs on 4.7.2: check a name against 4.7 before you use it. Never upgrade the engine because a skill assumes a newer one.
- **Hit-stop.** `game-feel` slows `Engine.time_scale`. Here only the thing that was hit stops, through `localized_hit_stop()`; the ball and the clock run on.
- **Speed cap.** `physics-tuning` limits speed to stop tunnelling. Never cap the ball's speed: use continuous collision or a cast.
- **Camera.** Shake may move the picture, never the player's aim.
- **Physics rate.** Theirs is 60 Hz. Ours is 90, with the same behaviour at 60, 90 and 120.
- **Tests.** Use our runner and `npm run sketch:ready`, not their `SceneTree` runner or CI step. Their commands start the engine without a save folder of its own: always set one.
- **Saves.** Write through `SafeStore`; do not add their `save_atomic`.
- **Unlocks.** They bring variety, never raw strength.
- **Playtests.** Where a skill asks the user to play, a fresh agent who did not build it plays instead. The owner plays when the game is done.
- **Documents.** No design document, `BRIEF.md` or journal in the repository. It is public.
- **Publishing.** `steam-publish` and `itch-publish` wait for the owner's yes.

No use here: the 2D, tilemap, C# and multiplayer skills, `game-jam`, `game-docs`, and every genre except `roguelike`.
