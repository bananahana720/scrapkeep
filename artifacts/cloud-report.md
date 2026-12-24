**A ball jammed between solid bodies now gets free, in parks and arenas.** After 4 s of pushing, with at least two different ways failed, it is set down at rest on the last place it rolled freely, more than 3 m away. Hull, scrap and view stay the same.

Branch `claude/wedged-ball`, code commit `2fd33bcce`. The module is `src/core/wedge_rescue.gd`; `flow.gd` calls its `step()`.

**New tests**
- `wedge_rescue_test`: PASS (81 checks). Low deck and closing corner at 60, 90 and 120 Hz, then park and arena.
- `wedge_rescue_never_test`: PASS (24)
- `wedge_rescue_holds_test`: PASS (20)
- `wedge_rescue_places_test`: PASS (11)

Each case that must be left alone also ran without its rule, and the ball moved. All planted faults were caught.

**Against trunk**
- `park_rescue_test`: PASS (33) on both.
- 40 other arena, park and flow tests ran. 32 pass. 8 fail with the same checks on trunk: `park_trestle_under_rescue`, `ending_sequence`, `hunt_hl_world_lighting`, `shift_variants`, `stage_locks`, `won_fight_shelter`, `arena_stands_camp`, `int_arena_standdown`.
- Lint, node-arch and load check pass.

**Cost per step:** 0.02 ms standing, 0.05 ms rolling or stuck, 0.84 ms at worst. 857 m of random driving in one park caused no rescue.

**Decided**
- Only time spent pushing counts; braking does not.
- If the last place is unsafe, it waits and does not pick an older one.
- In water, tubes or wind, every open way must have failed first.

**Not proven**
- No test of its own for: launch scene, talk, a mounted or planted ball, real line rides, wind.
- Jams were built on a test pad, not found in real parks.
- The fast crowd library did not load here, so the slower script ran.

**Open:** somebody with a screen should check how the camera follows the set-down.
