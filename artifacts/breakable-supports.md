# Breakable supports in park_islands and park_crown

Every thing a ball can break was broken in the running parks, and the park was compared before and up to 5 seconds
after. Tool: `sketches/core-loop/tools/breakable_supports.gd`. No game file was changed.

- 117 breakable things: 80 in `park_islands`, 37 in `park_crown`.
- **19 break without any result, all in `park_islands`.** 15 of them are supports or look or sound like one, 4 are loose boxes.
- `park_crown` has none.
- `net_span_housing` is confirmed: nothing happens when it breaks.

A bar in short: tier 1 breaks from 8 m/s. Tier 2 and up need 0.85 of cruise speed and a ball of at least that weight class.
The speed in the tables is the one it broke at, not the lowest that is enough.

`solid` or `result` is a proposal, not a decision. "Code only" means the map bake stays valid. The bake keeps a
checksum of the whole park json, so any change there needs a new one.

## Break without a result: supports, or things that look like one

| park | id | position (x, y, z) | what stands on it | how it breaks | what changed above | proposal | repair |
|---|---|---|---|---|---|---|---|
| park_islands | `east_wheel_1` | 101, 52.8, 641.1 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.4 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `east_wheel_2` | 99.2, 52.8, 648.1 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.4 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `east_wheel_3` | 106.2, 52.8, 649.9 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.4 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `east_wheel_4` | 108, 52.8, 642.9 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.2 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `fin_west_hoodoo_bulkhead` | -128, 77.9, 28 | nothing; only the name says support | tier 3; rolled at 15.9 m/s, weight class 3 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `lookout_bitts_1` | 26, 104.1, -672 | nothing; looks as if it held a mooring rope | tier 1; rolled at 16.3 m/s, weight class 1 | nothing | `result` | code only: the piece kind is a row in `smash_groups.gd`; give the kind something that lets go. Taking the piece out (`solid`) would need json and bake |
| park_islands | `lookout_capstan_1` | 22, 103.9, -668 | nothing; looks as if it held a mooring rope | tier 1; rolled at 17.2 m/s, weight class 1 | nothing | `result` | code only: the piece kind is a row in `smash_groups.gd`; give the kind something that lets go. Taking the piece out (`solid`) would need json and bake |
| park_islands | `lookout_windlass_1` | 21, 104.6, -676 | nothing; looks as if it held a mooring rope | tier 1; rolled at 16.9 m/s, weight class 1 | nothing | `result` | code only: the piece kind is a row in `smash_groups.gd`; give the kind something that lets go. Taking the piece out (`solid`) would need json and bake |
| park_islands | `mooring_rim_crib` | -250, 67, 110 | nothing; only the name says support | tier 2; rolled at 16.1 m/s, weight class 2 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `net_span_housing` | -146, 63.5, 182 | nothing on it, over it or against it; reads as the foot of a net | tier 4; rolled at 16.3 m/s, weight class 4 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `tramway_trestle_bulkhead` | -34, 79.1, -428 | nothing; only the name says support | tier 2; rolled at 15.9 m/s, weight class 2 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `west_wheel_1` | -159.4, 52.6, 500.5 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.3 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `west_wheel_2` | -157.9, 52.6, 493.5 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.3 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `west_wheel_3` | -164.9, 52.6, 491.9 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.3 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |
| park_islands | `west_wheel_4` | -166.4, 52.6, 499 | the big cable wheel: this is one of its 4 covers | tier 1; rolled at 16.3 m/s, weight class 1 | nothing | `result` | code only: `smash_groups.gd` already knows the group and its wheel; let the wheel stop, or drop, with the 4th cover |

The wheel covers go one by one; the wheel stands on its own posts and nothing in the code stops it after the 4th. (A wheel that turns all the time is a change the tool would not notice, so this was read in the code.) An enemy landed in the run while
the 4th east cover broke. That comes from the ball being near the Warden: it did not happen when the cover was broken by call.

## Break without a result: loose boxes and walls

They hold nothing and do not look as if they did. The proposal counts only if the new rule is meant for them too;
otherwise leave them. They can pay scrap or a card like any breakable.

| park | id | position (x, y, z) | what stands on it | how it breaks | what changed above | proposal | repair |
|---|---|---|---|---|---|---|---|
| park_islands | `lookout_rim_crates` | 46, 105.8, -690 | nothing; a loose block or box | tier 1; rolled at 16.4 m/s, weight class 1 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `lookout_stair_barricade` | -44, 107.1, -700 | nothing; a loose block or box | tier 2; rolled at 16.8 m/s, weight class 2 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `roost_apron_wall` | 308, 66, 34 | nothing; a loose block or box | tier 3; rolled at 16.1 m/s, weight class 3 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |
| park_islands | `west_shelf_crates` | -104, 75.6, 64 | nothing; a loose block or box | tier 1; rolled at 16.4 m/s, weight class 1 | nothing | `solid` | park json and new bake: take the row out and stand a fixed body there |

## Break with a result

"With the 4th" and the like: the group does something once enough of it is gone. Singles of a group that show
nothing alone are still listed here.

| park | id | position (x, y, z) | what stands on it | how it breaks | what changed |
|---|---|---|---|---|---|
| park_islands | cracked cache wall (`net_span_cache`) | 104, 74.7, 98 | the crew sign | ball thrown at 30 m/s | the wall crumbles, the cache pays |
| park_islands | secret lookout cache wall (`Secret_highdraft_lookout`) | -128, 63.5, 178 | the crew sign | ball thrown at 29 m/s | the wall crumbles, the cache pays |
| park_islands | relic cache wall (`relic_cache`) | -244.4, 68.9, 80.7 | the roof of the cache | ball thrown at 30 m/s | the wall crumbles, the cache is open |
| park_islands | radio cache wall (`find_islands_lookout_radio`) | 298.5, 67.8, 1 | the roof of the cache | ball thrown at 29 m/s | the wall crumbles, the cache is open |
| park_islands | cage bars (`tally_cage`) | -287.8, 76, -96.7 | the hanging cage | ball thrown at 30 m/s | the gate goes, the pilot is free |
| park_islands | `activity_camp_camp_anvil` | 103.9, 79.4, 61.9 | its machine | tier 4, 60 hp, 1 roll; rolled at 15.5 m/s, weight class 4 | the nest is broken, the pay appears |
| park_islands | `cage_ropes_1` | -290.2, 77.6, -81.5 | the hanging cage | tier 1; rolled at 16.5 m/s, weight class 1 | both ropes go together, the cage drops, the pilot is free |
| park_islands | `cage_ropes_2` | -285.8, 77.6, -81.5 | the hanging cage | tier 1; went with `cage_ropes_1` | both ropes go together, the cage drops, the pilot is free |
| park_islands | `camp_chute_cutters` | -130, 77.4, 84 | its machine | tier 2, 100 hp, 1 roll; rolled at 15.7 m/s, weight class 2 | the nest is broken |
| park_islands | `camp_dropship_anchor_crew` | -286, 75.6, -19.9 | its machine; the zip line runs close by | tier 4, 160 hp, 4 rolls; rolled at 15.7 m/s, weight class 5 | the nest is broken |
| park_islands | `camp_lookout_cutters` | -48, 105.4, -655 | its machine | tier 2, 100 hp, 1 roll; rolled at 16.1 m/s, weight class 2 | the nest is broken |
| park_islands | `camp_loom_nets` | 38, 78, 70 | its machine | tier 3, 100 hp, 2 rolls; rolled at 15.3 m/s, weight class 3 | the nest is broken, the floor over the slot opens |
| park_islands | `camp_mooring_anchor_crew` | -305.9, 75.8, 20 | its machine | tier 4, 140 hp, 3 rolls; rolled at 16.3 m/s, weight class 5 | the nest is broken |
| park_islands | `camp_roost_kites` | 262, 67.6, 20 | its machine | tier 2, 160 hp, 4 rolls; rolled at 15.8 m/s, weight class 5 | the nest is broken |
| park_islands | `camp_tram_cutters` | 48, 84.2, -424 | its machine | tier 2, 120 hp, 2 rolls; rolled at 15.8 m/s, weight class 2 | the nest is broken |
| park_islands | `fin_cloths_1` | 0, 126, -314 | the big veil, by its look | tier 1; hangs in the air, broken by call | nothing alone; the 3rd broken cloth brings the veil down |
| park_islands | `fin_cloths_2` | 0, 124, -292 | the big veil, by its look | tier 1; hangs in the air, broken by call | nothing alone; the 3rd broken cloth brings the veil down |
| park_islands | `fin_cloths_3` | 0, 119.7, -270 | the big veil, by its look | tier 1; hangs in the air, broken by call | the 3rd broken cloth brings the veil down |
| park_islands | `fin_cloths_4` | 0, 114, -236 | the big veil, by its look | tier 1; hangs in the air, broken by call | nothing alone; the 3rd broken cloth brings the veil down |
| park_islands | `fin_cloths_5` | 0, 108.5, -198 | the big veil, by its look | tier 1; hangs in the air, broken by call | nothing alone; the 3rd broken cloth brings the veil down |
| park_islands | `halt_spools_1` | 0, 80.3, -452 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `halt_spools_2` | -1.9, 80.1, -446.5 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `halt_spools_3` | 1.9, 80.1, -446.5 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `halt_spools_4` | -3.8, 79.9, -441 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `halt_spools_5` | 0, 79.9, -441 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `halt_spools_6` | 3.8, 79.9, -441 | nothing; stacked beside each other | tier 1; rolled at 16.0 m/s, weight class 1 | the spool rolls off as a load |
| park_islands | `kite_sails_mast_2` | 312, 71.1, -19 | the sail | tier 1; rolled at 15.9 m/s, weight class 1 | the sail comes down and leaves |
| park_islands | `kite_sails_mast_3` | 262, 74.2, -12 | the sail | tier 1; rolled at 15.9 m/s, weight class 1 | the sail comes down and leaves |
| park_islands | `lookout_screens_1` | -13, 104.5, -661.7 | nothing | tier 1; rolled at 18.2 m/s, weight class 1 | after 2 the wind takes the other 4, one after the other |
| park_islands | `lookout_screens_2` | -7.8, 104.6, -662.6 | nothing | tier 1; went with `lookout_screens_1` | after 2 the wind takes the other 4, one after the other |
| park_islands | `lookout_screens_3` | -2.6, 104.7, -663.5 | nothing | tier 1; went with `lookout_screens_1` | after 2 the wind takes the other 4, one after the other |
| park_islands | `lookout_screens_4` | 2.6, 104.7, -663.5 | nothing | tier 1; went with `lookout_screens_1` | after 2 the wind takes the other 4, one after the other |
| park_islands | `lookout_screens_5` | 7.8, 104.6, -662.6 | nothing | tier 1; went with `lookout_screens_1` | after 2 the wind takes the other 4, one after the other |
| park_islands | `lookout_screens_6` | 13, 104.5, -661.7 | nothing | tier 1; went with `lookout_screens_1` | after 2 the wind takes the other 4, one after the other |
| park_islands | `loom_curtain_1` | -4.7, 79.4, 36 | the crossbar with the thread curtain | tier 1; rolled at 15.9 m/s, weight class 1 | the post falls, the crossbar comes down 5.8 m |
| park_islands | `loom_curtain_2` | 4.7, 79.4, 36 | the crossbar with the thread curtain | tier 1; rolled at 15.9 m/s, weight class 1 | the post falls (the crossbar was already down) |
| park_islands | `loom_dye_1` | -7, 76.7, 50 | nothing | tier 1; rolled at 16.3 m/s, weight class 1 | the dye spills: a slick 40 m long |
| park_islands | `loom_dye_2` | 8, 76.3, 58 | nothing | tier 1; rolled at 16.3 m/s, weight class 1 | the dye spills: a slick 40 m long |
| park_islands | `loom_dye_3` | -7, 75.2, 82 | nothing | tier 1; rolled at 16.3 m/s, weight class 1 | the dye spills: a slick 40 m long |
| park_islands | `loom_dye_4` | -27, 79, 2 | nothing | tier 1; rolled at 16.3 m/s, weight class 1 | the dye spills: a slick 40 m long |
| park_islands | `loom_dye_5` | 31, 81.1, -44 | nothing | tier 1; rolled at 16.3 m/s, weight class 1 | the dye spills: a slick 40 m long |
| park_islands | `loom_frames_1` | 2.2, 85.7, -34 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_2` | -2.2, 85.3, -25 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_3` | 2.2, 84.8, -16 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_4` | -2.2, 84.4, -7 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_5` | 2.2, 84, 2 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_6` | -2.2, 83.6, 11 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_7` | 2.2, 83.2, 20 | the threads to the loom | tier 1; rolled at 16.0 m/s, weight class 1 | its own threads snap and wind in; with the 8th the floor opens |
| park_islands | `loom_frames_8` | -2.2, 82.7, 29 | the threads to the loom | tier 1; rolled at 15.5 m/s, weight class 1 | the last of 8: the floor over the slot opens, the net nest stops |
| park_islands | `quay_baskets_1` | -298, 67.9, 97.1 | the quay deck, by its look | tier 1; rolled at 16.3 m/s, weight class 1 | nothing alone; with the 6th the quay deck rises into a ramp |
| park_islands | `quay_baskets_2` | -293.3, 68, 94.4 | the quay deck, by its look | tier 1; rolled at 16.4 m/s, weight class 1 | nothing alone; with the 6th the quay deck rises into a ramp |
| park_islands | `quay_baskets_3` | -295.1, 67.7, 102.3 | the quay deck, by its look | tier 1; went with `quay_baskets_1` | nothing alone; with the 6th the quay deck rises into a ramp |
| park_islands | `quay_baskets_4` | -290.4, 67.8, 99.7 | the quay deck, by its look | tier 1; went with `quay_baskets_2` | nothing alone; with the 6th the quay deck rises into a ramp |
| park_islands | `quay_baskets_5` | -292.2, 67.5, 107.6 | the quay deck, by its look | tier 1; rolled at 16.3 m/s, weight class 1 | nothing alone; with the 6th the quay deck rises into a ramp |
| park_islands | `quay_baskets_6` | -287.5, 67.6, 104.9 | nothing touches it; the tram towers' mesh runs close by | tier 1; rolled at 16.4 m/s, weight class 1 | the last of 6: the quay deck rises into a ramp |
| park_islands | `roost_deck_kites_1` | 252, 67.3, -31.5 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | nothing alone; with the 5th the kite nest stops |
| park_islands | `roost_deck_kites_2` | 264, 67.3, -30.5 | nothing | tier 1; rolled at 16.0 m/s, weight class 1 | nothing alone; with the 5th the kite nest stops |
| park_islands | `roost_deck_kites_3` | 276, 67.2, -25 | nothing | tier 1; rolled at 16.5 m/s, weight class 1 | nothing alone; with the 5th the kite nest stops |
| park_islands | `roost_deck_kites_4` | 286, 67, -17 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | nothing alone; with the 5th the kite nest stops |
| park_islands | `roost_deck_kites_5` | 292, 66.7, -7 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the last of 5: the kite nest stops |
| park_islands | cracked wall `saddle_seam` | -160, 78.7, 32 | nothing | ball thrown at 30 m/s | the wall crumbles, the way is open |
| park_crown | cracked cache wall at the south | 226, 26.5, -452 | the crew sign | ball thrown at 29 m/s | the wall crumbles, the cache pays |
| park_crown | relic cache wall (`relic_cache`) | 36.6, 43.8, -565.3 | the roof of the cache | ball thrown at 30 m/s | the wall crumbles, the cache is open |
| park_crown | storm bunker front wall (`Secret_highdraft_storm_bunker`) | -208, 45.5, -218 | the shelter's shell | ball thrown at 30 m/s | the shelter opens: inside shown, front gone, the cache pays |
| park_crown | `camp_alcove_anchor_crew` | -55, 62.9, -172 | its machine; the crew sign | tier 3, 75 hp, 1 roll; rolled at 17.5 m/s, weight class 3 | the nest is broken, the pay appears |
| park_crown | `camp_drum_nets` | -62, 110.6, 205 | its machine; the crew sign | tier 3, 85 hp, 1 roll; rolled at 19.6 m/s, weight class 3 | the nest is broken, the pay appears |
| park_crown | `camp_gauntlet_anchor_crew` | 2, 98.1, 180.9 | its machine | tier 4, 80 hp, 1 roll; rolled at 16.2 m/s, weight class 4 | the nest is broken, the pay appears |
| park_crown | `camp_mast_cutters` | 0, 46.7, -608 | its machine | tier 2, 65 hp, 1 roll; rolled at 15.4 m/s, weight class 2 | the nest is broken |
| park_crown | `camp_needle_kites` | -265, 43.6, -150 | its machine; the crew sign | tier 2, 55 hp, 1 roll; rolled at 15.8 m/s, weight class 2 | the nest is broken, the pay appears |
| park_crown | `charge_jar_-48_202` | -48, 103.1, 202 | nothing | tier 1; went with `charge_jar_-52_202` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_-48_208` | -48, 102.7, 208 | nothing | tier 1; went with `charge_jar_-52_202` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_-52_202` | -52, 104.7, 202 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_-52_208` | -52, 104.3, 208 | nothing | tier 1; went with `charge_jar_-52_202` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_41_137` | 41, 106, 137 | nothing | tier 1; rolled at 16.2 m/s, weight class 1 | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_41_143` | 41, 105.5, 143 | nothing | tier 1; went with `charge_jar_41_137` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_45_137` | 45, 107.3, 137 | nothing | tier 1; went with `charge_jar_41_137` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | `charge_jar_45_143` | 45, 106.9, 143 | nothing | tier 1; went with `charge_jar_41_137` | all 4 jars burst, the ball carries the lightning charge |
| park_crown | cracked wall `drum_locker` | -66, 119.8, 104 | nothing | ball thrown at 31 m/s | the wall crumbles, the way is open, the cache pays |
| park_crown | `freight_bale_1` | 0, 52.6, -658 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the bale rolls off as a load for up to 4 s |
| park_crown | `freight_bale_2` | -6, 50.7, -646 | nothing | tier 1; rolled at 16.2 m/s, weight class 1 | the bale rolls off as a load for up to 4 s |
| park_crown | `freight_bale_3` | -11, 64, -205 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the bale rolls off as a load for up to 4 s |
| park_crown | `freight_barrel_1` | 5, 50.6, -646 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the barrel rolls off as a load for up to 4 s |
| park_crown | `freight_barrel_2` | 12, 53.3, -659 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the barrel rolls off as a load for up to 4 s |
| park_crown | `freight_barrel_3` | -21, 63.2, -197 | nothing | tier 1; rolled at 16.4 m/s, weight class 1 | the barrel rolls off as a load for up to 4 s |
| park_crown | `meter_cabinet_1` | 32, 106.7, 88 | stands inside the meter house, carries nothing of it | tier 1; rolled at 16.5 m/s, weight class 1 | the counter goes down; with the 6th the lamp of the house goes out |
| park_crown | `meter_cabinet_2` | 36, 107.8, 88 | stands inside the meter house, carries nothing of it | tier 1; went with `meter_cabinet_1` | the counter goes down; with the 6th the lamp of the house goes out |
| park_crown | `meter_cabinet_3` | 40, 109, 88 | stands inside the meter house, carries nothing of it | tier 1; rolled at 16.1 m/s, weight class 1 | the counter goes down; with the 6th the lamp of the house goes out |
| park_crown | `meter_cabinet_4` | 32, 106.6, 91 | stands inside the meter house, carries nothing of it | tier 1; rolled at 16.5 m/s, weight class 1 | the counter goes down; with the 6th the lamp of the house goes out |
| park_crown | `meter_cabinet_5` | 36, 107.7, 91 | stands inside the meter house, carries nothing of it | tier 1; went with `meter_cabinet_4` | the counter goes down; with the 6th the lamp of the house goes out |
| park_crown | `meter_cabinet_6` | 40, 108.9, 91 | stands inside the meter house, carries nothing of it | tier 1; rolled at 16.1 m/s, weight class 1 | the last of 6: the lamp of the house goes out |
| park_crown | `storm_kite_1` | -252, 42.3, -169 | its kite and line | tier 1; rolled at 15.9 m/s, weight class 1 | kite and line leave |
| park_crown | `storm_kite_2` | -258, 42.3, -169 | its kite and line | tier 1; rolled at 15.9 m/s, weight class 1 | kite and line leave |
| park_crown | `storm_kite_3` | -264, 42.3, -169 | its kite and line | tier 1; rolled at 15.9 m/s, weight class 1 | kite and line leave |
| park_crown | `storm_kite_4` | -270, 42.3, -169 | its kite and line | tier 1; rolled at 15.9 m/s, weight class 1 | kite and line leave |
| park_crown | `yard_peg_1` | -76, 63.6, -198 | its rope to the big sheet | tier 1; rolled at 16.5 m/s, weight class 1 | its rope goes; with the 4th the sheet swings down |
| park_crown | `yard_peg_2` | -76, 62.8, -189 | its rope to the big sheet | tier 1; rolled at 16.5 m/s, weight class 1 | its rope goes; with the 4th the sheet swings down |
| park_crown | `yard_peg_3` | -76, 62, -180 | its rope to the big sheet | tier 1; rolled at 16.5 m/s, weight class 1 | its rope goes; with the 4th the sheet swings down |
| park_crown | `yard_peg_4` | -76, 61.2, -171 | its rope to the big sheet | tier 1; rolled at 16.5 m/s, weight class 1 | its rope goes; the last of 4: the sheet swings down, the west ledge can be rolled on |

## Proof

- **Known result found:** `yard_peg_1` to `yard_peg_4` drop the sheet in `park_crown`; `cage_ropes_1` frees the cage in `park_islands`.
- **Planted fault:** `--plant` stands one support that does nothing under a beam. The list without it has 19 things
  without a result, all in `park_islands`. With it, `park_islands` has the same 19 and `planted_support`; `park_crown` has 0 and `planted_support`.
- **Second way:** with `--call` each thing in the breakables list is broken while the ball stands still. The same 19 come out.
- The two relic cache walls went before their turn in the full run and were broken in a run of their own.

## What the tool cannot see

- Where the copies of about 70 kinds of drawn mesh stand in each park (plants, scatter, ropes, lamps). Without a graphics card the
  engine does not give their places, so one of them could stand on a breakable unnoticed.
- Motion made only by a shader, sound, and particles as such. Whether a result is clear enough to a player needs a look at a screen.
- Small loose props that the ball kicks away; they have no body and are not in the breakables list.
- Breaks that need a hook, a slam, a blast or a sprint, for things outside the breakables list. There it throws the ball at
  29 to 31 m/s, at most twice, at two of each make and size, and at nothing larger than 40 m.
- `fin_cloths_1` to `_5`: the ball did not reach them in the air. They were broken by call, so their result is shown, not the hit.
- Events that would not start when called: `fin_rim_collapse` and `raft_drop`. Also what a Warden fight brings.
- What enemies do about a break: the parks were kept calm, and the native crowd library does not load on this machine.
- Places that change from run to run: one seed was used.
- Results that come later than 5 seconds, and changes to something that moves by itself all the time.

- Anything newer than trunk `e50d497680`, on which this ran. In trunk `481194cc5` the two park jsons, `smash_groups.gd`,
  `smash_show.gd` and `destructibles.gd` are the same, so the 19 rows should still hold; it was not run there.

## Run it again

```
XDG_DATA_HOME="$PWD/artifacts/local/supports" godot --headless --audio-driver Dummy --fixed-fps 60 \
  --path sketches/core-loop -s res://tools/breakable_supports.gd -- --park=5 --do=registry
```

`--park=6` is `park_crown`. `--do=sweep,events` looks outside the breakables list, `--plant` adds the planted fault, `--call` breaks by
call, `--shard=0/2` takes half. About 5 to 13 minutes a park.
