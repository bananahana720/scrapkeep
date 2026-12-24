# Hunt: ball and tools

Six faults repaired on `claude/hunt-ball-tools`, worst first. Each test was red before, green after.

1. A smash ate throws: steam gave no lift, launchers fell short, big moves landed 22 m off (now 1 m). `player_ball.gd:1394`, `thrown_mid_smash` (16 of 33 red). 7032e823b
2. The Magnet Sling dragged Brindle's solid body 6 m from where he is drawn, for the whole fight. `magnet_sling.gd:162`, `active_sling`. b78f0d39d
3. Open Frame's second shot failed for silo, torch and quake; silo shells hung in the sky. `silo_battery.gd:131`, `active_silo/torch/quake`. 567bc6a67
4. Cog Scoop did nothing for scrap. `build.gd:2100`, `w50_isaac_economy`. 031c1b1f4
5. A stage clear during wind-up ate the charge. `active_rack.gd:43`, `active_silo`. 9a5c9dd41
6. Packed a Spare was spent on full pieces. `maker_bonuses.gd:326`, `maker_bonuses`. 51b69dfc1

**Open**
- A jump, vault or claw leap during a smash is dragged down: a feel decision.
- First park: `crest_trebuchet` throws the ball into `pipe_east`, 12-19 m short.
- `kilns_lines`: ball held at (-152,-4), also without my changes.

**Suspected**
- Barrage Spring, Flywheel and Reserve Tank do little or nothing for some pilots.
- Audit Die is spent with nothing to reroll.
- Foreman's Memo may place machines inside walls.

**Checks**
Lint and load check pass. Eleven related tests are red with and without my changes: kilns_lines, world_momentum, rivet_kit, landing_owner, spine_run, spine_worlds, ultimate_band_return, companion_cue/drop/escape/restart. The slower crowd path ran. The great machine's throw got repair 1 without its own test.

**Not read**: drawing-only files, camera lens placement, jury-rig synergies, some part tables. My second look still found faults 2 and 6, so the area is not proven clean.

**Needs a screen**: smash into steam, launcher and big move; Open Frame volleys.
