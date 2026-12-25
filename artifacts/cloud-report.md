# Snap guard

**Player:** a ball that hits a machine just as it jumps bounces off as from a standing one. Before, it left at 15.7 instead of 9.4 m/s. A resting ball is never thrown.

**Cause:** not the engine's bounce plus the report, and no lost speed. In the contact step the ball already overlaps the machine. The guard's shape cast ignores a body it starts in, so the guard used a flat normal. At 60 Hz the guard took the normal at first touch, but the engine takes it one step after the bounce. Both are fixed in `_side()` in `snap_guard.gd` (3faa08e7e).

**Tests**
- snap_guard_test: PASS (27), 39 s
- snap_guard_60_test: PASS (92), 49 s, at most 9.9 % off
- snap_guard_90_test: PASS (336), 85 s, at most 6.0 % off
- snap_guard_120_test: PASS (92), 55 s, at most 5.3 % off
- All 8 planted faults turn their named check red.
- combat_delivered_damage_test: exit 0. enemy_prop_crew_test: PASS (19).
- 493 tests run, reds repeated on trunk: no red is left that comes from the guard. 21 seeded Warden fights last exactly as long as on trunk.
- boss_posture_test and boss_flow_test needed the scooter to settle before the ball is placed. Their checks are unchanged.

**Cost, 40 machines near:** 0.10 ms a step at rest, 0.15 moving, 0.32 with three jumping every step. A whole step is about 5.8 ms.

**Not proven**
- At 40 m/s the ball was up to 10.4 % off at 90 Hz (bare test scene).
- alpha_posture_bands (both), bot_skill_bar and bot_relay_stake did not finish here.
- The fast crowd library did not load, so crowds ran on the script path.
- Nobody has seen it on a screen.

**Open:** caisson_hit_test, pipe_works_test and cave_vault_leave_test change result between runs without the guard too.
