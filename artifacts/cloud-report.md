# Hunt: park machines

Four faults, all proven and repaired. Each test failed before its repair and passes now.

1. Continue refilled opened lockers behind valves and cracked walls (five parks), so they paid a part each time. `contraptions.gd:919`, 94b09fe8b. `sealed_cache_continue_test`: 9 of 20 failed, now PASS (20).
2. Crown: the hauler is beaten by knocking it off its raft, but its crate then lay under the net, out of reach. It lands on a deck now. `activities.gd:3189`, 5f6462c7c. `bounty_over_sky_test`: crate at height 0, now 94, PASS (9).
3. Flume: the four drums paid their 150 cogs again after each Continue. `fender_run.gd:161`, f1ac6c1d7. `fender_continue_test`: 4 of 12 failed, now PASS (12).
4. Crown: the kite camp's prize hung too high for a rolling ball. `activities.gd:3404`, 9bffc3c4c. `camp_prize_reach_test`: now PASS (18).

**Open:** Islands wall `saddle_seam` (`park_islands.json:121`) names a locker, but without `face` none is built. Breaking it gives only the one-time journal bonus. The direction is a layout decision.

**Suspected:** the Pit's throw bin is full again after Continue.

**Checks:** lint, node-arch and the full load check pass. 28 of 33 neighbouring tests pass. These five fail with the same lines on the untouched trunk: `park_park_dam`, `relay_park`, `companion_drop`, `fender_run`, `world_momentum`.

**Not proven:** the engine import crashes in its second pass (SIGABRT), so there is no import stamp. The slower crowd script ran. Somebody with a screen should look at an opened valve, a broken wall and the raised flags after Continue.

**Not read:** in `park/`: graph, terrain, recipes, schema, stamps, rock, industrial_kit, cliff_shape, cliff_skin, crag_shape. Only partly read: `events/natural`, `perch_relay`, `smash_show`, `catch_net`, `great_bout`, `great_climb`, `trough_burst`, `trough_bridge`.
