# What HazardCycle.tla stands for

`models/HazardCycle.tla` checks a storm's sought strike in the Spillway and the enemies it strikes. This page maps each step to the code. `scripts/gate/model-receipts.mjs` reads every source path on this page as the list of covered files, and the last line as the sync commit.

The covered files: `sketches/core-loop/src/world/events/storm_seek.gd` (the seek), `sketches/core-loop/src/world/events/natural.gd` (the storm that steps it), `sketches/core-loop/src/world/events/hazard_hits.gd` (the enemy strike) and `sketches/core-loop/src/combat/silt_boil.gd` (the stall test).

## Steps

| Model step                                              | Code                                                                                                                                                                                              |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `World` (the ball, an enemy, the ball's speed, a storm) | The storm's `_physics_process` feeds `StormSeek.observe` every tick; the event director steps a live lightning row (`_hazard`, then `_seek`)                                                      |
| `mode = "stalled"`                                      | `StormSeek.sought()`: below cruise (`SpeedTier`) for `SLOW_S`, and `SiltBoil.stalled()` on the last ten seconds                                                                                   |
| `CanBegin`                                              | `StormSeek.step`: no tell begins when `left_s < TELL_S + LIVE_S`                                                                                                                                  |
| `Begin`                                                 | `StormSeek.step`: one `Hazard` committed on the ball's spot (`commit_annulus`); `_seek` sends the `lightning_mark` cue                                                                            |
| `Fill`                                                  | `Hazard.step` while `state == WARN` (`TELL_S` 1.2 s, never under the hazard's 1.0 s floor)                                                                                                        |
| `Strike`                                                | `StormSeek.step` on the tick the warning ends: `hit` runs once; `_seek` tests the ball with `hazard.contains` and strikes enemies through `HazardHits.strike` with the same `contains`            |
| `Cleared`                                               | `StormSeek.clear()`, called from the storm's `_end` for a lightning row and from `release`; `StormSeek.stand_down()` drops a tell the same way when the ball enters a place a storm does not seek |
| `Cool`, `Rested`                                        | `StormSeek` `REST_S`, counted down in `observe`                                                                                                                                                   |

## Ticks and seconds

One model tick is 0.3 s: `TellTicks` 4 is the 1.2 s tell and `MinTell` 2 the 0.6 s fairness floor. `RestTicks` 3 and `StormTicks` 10 are shorter than the code's 5 s rest and 20 s storm; they set how large the bound in `StalledSought` is, not the order of steps. The seconds are read by `sketches/core-loop/tests/hazards_hit_everyone_test.gd`.

## Configs

| Config                       | Stands for                                                  | Must report                                             |
| ---------------------------- | ----------------------------------------------------------- | ------------------------------------------------------- |
| `hazard-today`               | every guard in place                                        | no break, in at least the pinned 45,981 distinct states |
| `hazard-broken-notell`       | the strike lands on the first tick                          | `TellBeforeStrike` breaks                               |
| `hazard-broken-seekrolling`  | any ball is sought                                          | `RollingNeverSought` breaks                             |
| `hazard-broken-strikeatball` | the strike re-aims at the ball                              | `TellBeforeStrike` breaks                               |
| `hazard-broken-skipenemies`  | the strike passes over enemies                              | `EnemyStruck` breaks                                    |
| `hazard-broken-noseek`       | no storm seeks                                              | `StalledSought` breaks                                  |
| `hazard-broken-hitanywhere`  | the strike hits the ball without the `hazard.contains` test | `BallOnlyWhereTold` breaks                              |

## Not modelled

The dome's own fixed strike circle, floods, the boiler's steam cone and the reactor's fallout ring (each strikes enemies through the same `HazardHits.strike` call; the test and `park_events_industrial_test` cover them), the places a storm does not seek (the reward gates, the launch, an engaged Warden's ring and the calm bay: `SiltBoil.exempt` and `bay.inside`, read in `sketches/core-loop/src/world/events/natural.gd` `_seek_exempt` and pinned by the test), more than one enemy, the enemy's death and drop, and anything drawn or heard.

## Sync history

Sync commit: `4657692058523576912f6adeaf30d560a6ffa8c9` (25 November 2026, Phase 3 formal maintenance, prior sync chain in git history: `sketches/core-loop/src/world/events/storm_seek.gd`, `sketches/core-loop/src/world/events/hazard_hits.gd`, `sketches/core-loop/src/combat/silt_boil.gd` had `/no-comments` only, and `sketches/core-loop/src/world/events/natural.gd` added `static func prewarm(terrain, next_stage)`; seek, tell, strike, cool, and `HazardHits.strike` unchanged; in sync)

Sync commit: bc04ecbb8c75852720fa77fa3b16d471571517bc (27 November 2026, formal sync on promote/main: of the covered files only sketches/core-loop/src/combat/silt_boil.gd added _ctx.get("calm") == true to instance _exempt() to quell rings in calm mode, inside HazardCycle.tla's unmodelled SiltBoil.exempt boundary while leaving static exempt() and seek/tell/strike/cool unchanged; hazard-today clean in 45,981 distinct states, 6/6 plants caught, hazards_hit_everyone_test 63/63 PASS; in sync)

Sync commit: cf3d8830247fa87617b1e07505551c698b430fa2 (4 December 2026, F6 on the Mac Studio: of the covered files sketches/core-loop/src/world/events/hazard_hits.gd, sketches/core-loop/src/world/events/natural.gd and sketches/core-loop/src/world/events/storm_seek.gd changed since bc04ecbb8; read every changed function and commits b57fcd82a, a1ab62d11, 905142f38 and 41eceb580: every storm_seek.gd function is unchanged, its Hazard and SpeedTier preloads moved to src/combat and src/core, and the unread MIN_TELL_S went (the model's MinTell is the 0.6 s fairness floor, which the Hazard's 1.0 s MIN_WARN already exceeds); HazardHits.strike takes the group name from Groups.ENEMY; natural.gd's park land-fact sound relay moved to audio.gd and it calls EventGround.rectangle, PaletteMaterials, terrain.stage_root_key and cave_roofs; the moved Hazard keeps step as it was and contains with the same flat helper, now in BossAttacks; zero seek, tell, strike, cool or enemy-strike steps changed; hazard-today clean in 45,981 distinct states, 6/6 plants caught; in sync)
