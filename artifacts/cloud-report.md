# Suite 1224-2 on ce8eddd7d2

Nothing changed for a player or a builder: tests only. Commits add `artifacts/cloud-log.txt` and this report.

**Ran 112 of 112. Runner verdicts: 0 PASS, 112 FAIL. None without a verdict, none repeated.**

- **94**: exit 0, every check passed. Red only because `horde_stepper` does not load (GLIBC_2.43 missing).
- **3**: exit 0, checks passed, other error lines too.
- **15**: exit 1. Real reds on this VM.

So by the CLOUD-WORKER rule (exit 0, no SCRIPT ERROR), 97 are green.

**Import caveat:** Godot crashed at editor shutdown on every import try. All 4965 assets were present afterwards, so I wrote the import stamp by hand with `writeImportStamp`. It is not a clean import.

**Not proven:** which reds are new (no base run); anything on the native crowd path; pictures, frame times, sound.

**Open:** `telegraph_timing_pack_test` is in KNOWN-FAILING.tsv as a load flake; the other 14 exit-1 tests are not listed. `horde_native_ulp_parity_test` expects the native library, though one of its lines also shows misses on the script path (`gd_miss=3`). `tree_bot_test` child runs hit a 110 s limit, possibly this VM's speed (not checked).

## The 15 with exit 1

### FAIL telegraph_timing_pack_test exit=1 841.4s
```
the test exited with code 1
[chaser 50 solo spawns attacked] 25 of 50 attacked; skips ["no attack in 600 frames", "no attack in 600 frames"] -> FAIL
[line_cutter lead matches the record] lead 0.911..0.911 s, record pre_shoot 0.75 s, within one tick -> FAIL
[kite_drone lead matches the record] lead 0.911..0.911 s, record pre_shoot 0.80 s, within one tick -> FAIL
[splitter_pod 50 solo spawns attacked] 0 of 50 attacked; skips ["no attack in 600 frames", "no attack in 600 frames"] -> FAIL
[zero kinds outside] 30 kinds measured, outside: ["chaser", "splitter_pod"] -> FAIL
```

### FAIL tree_bot_test exit=1 304.7s
```
the test exited with code 1
[seed 0 random branch] exit -1 (timed out) in 110 s, no verdict -> FAIL
[seed 1 random branch] exit -1 (timed out) in 110 s, no verdict -> FAIL
[seed 2 random branch] exit -1 (timed out) in 110 s, no verdict -> FAIL
```

### FAIL horde_native_ulp_parity_test exit=1 67.5s
```
the test exited with code 1
[1-step FAR velocity at split offsets matches baseline float64 bit-for-bit on native and GDScript] checked=8 nat_miss=3 gd_miss=3 -> FAIL
[native C++ stepper was active during 60/90/120 Hz ULP parity pass]  -> FAIL
[EVT_SYNC_RATE pauses and steps on the same tick with 0-ULP native/GDScript parity at 60/90/120 Hz] hz=60 active=false nat=(19.902884->19.887327 paused=true) gd=(19.902884->19.887327 paused=true) -> FAIL
[native <-> GDScript overlay handoff keeps 0-ULP parity with zero FAR teleport at 60/90/120 Hz] hz=60 toggles=false resume_step=0.0750 (max 0.0850) far=(91.10167, 15.6295, -9.585963) vs (91.10167, 15.6295, -9.585963) mid=(15.90793, 17.19797, 24.28647) vs (15.90793, 17.19797, 24.28647) -> FAIL
[EVT_SOAKED expiry keeps 0-ULP parity with zero teleport on MID/FAR mag_trapper, winch_drone, chaser at 60/90/120 Hz] hz=60 active=false sizes=6/6 -> FAIL
[EVT_SYNC_RATE with horde_on uses pre-step snap grid with 0-ULP parity for FAR mag_trapper, winch_drone, chaser at 60/90/120 Hz] hz=60 active=false sep_fired=true sh3=(-1.91009, 0.0, -1.407658) sh4=(0.120579, 0.0, -2.731455) -> FAIL
[FAR FLAG_STEERS_MESH yaw cache stays bit-identical across native/GDScript handoff at 60/90/120 Hz] hz=60 active=false handoff_yaw=1.810560/1.810560 mesh=1.810560/1.810560 end_yaw=1.810560/1.810560 -> FAIL
[mag_trapper pit goes live on the exact same tick under native and GDScript HordeSoA] active=false nat=236 gd=236 -> FAIL
[winch_drone catches the ball on the exact same tick under native and GDScript HordeSoA] active=false nat=-1 gd=-1 -> FAIL
```

### FAIL relay_park_test exit=1 78.6s
```
the test exited with code 1
[the Crown has a Hauler and a raised charge lane] (215.5, 94.0, 181.9) -> FAIL
[expected check count] got 22, want 27 -> FAIL
```

### FAIL pack_telegraph_record_test exit=1 73.1s
```
the test exited with code 1
[mag_trapper recovery lasts the shared value] measured 0.000 s, RECOVERY 0.75 s, within one tick -> FAIL
[mag_trapper stands still and starts nothing in recovery] drift 0.000 m (at most 0.25), warned inside false -> FAIL
[ramp_flipper recovery lasts the shared value] measured 1.211 s, RECOVERY 0.75 s, within one tick -> FAIL
[boom_tender recovery lasts the shared value] measured 2.011 s, RECOVERY 0.75 s, within one tick -> FAIL
[pit_jaw stands still and starts nothing in recovery] drift 5.400 m (at most 0.25), warned inside false -> FAIL
[line_cutter pre-shoot is its warn] record 0.75, warn_seconds 0.90 -> FAIL
[kite_drone pre-shoot is its warn] record 0.80, warn_seconds 0.90 -> FAIL
[splitter_pod recovery measured] no recover in 1500 frames -> FAIL
```

### FAIL world1_run_test exit=1 1266.3s
```
the test exited with code 1
ERROR: Solid contact /root/Game/@CharacterBody3D@9612 (chaser) shape 0 at (-127.4394, 23.7282, -53.23403), 85.43 m/s, step 19894 travel (-0.064873, 0.238091, -0.916592) m turn 0.00 deg
SCRIPT ERROR: Assertion failed.
```

### FAIL matchup_lab_test exit=1 558.7s
```
the test exited with code 1
```

### FAIL park_props_test exit=1 62.6s
```
the test exited with code 1
[park_dam: 465 instances (17 litter) pass every placement rule] 4 violations, first [{ "vignette": "low_spool_stub_121", "kind": "cable_drum", "pos": (52.0, -0.25081, 470.0), "rule": "home_clear", "detail": "within 25 m of home powerhouse_trappers" }, { "vignette": "low_spool_stub_121", "kind": "desert_scrub", "pos": (53.23615, -0.185659, 472.4232), "rule": "home_clear", "detail": "within 25 m of home powerhouse_trappers" }, { "vignette": "mid_hat_wall_122", "kind": "lunch_pail", "pos": (42.14857, -0.662465, 474.1981), "rule": "home_clear", "detail": "within 25 m of home powerhouse_trappers" }] -> FAIL
[park_islands expansion matches its pin] the ints, strings or nesting changed -> FAIL
```

### FAIL alpha_posture_bands_w23_test exit=1 466.4s
```
the test exited with code 1
ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@2936 (drill_crew) shape 2 at (36.29451, -10.889, 128.368), 84.66 m/s, step 5616 travel (0.781025, 0.000003, -0.524284) m turn 0.00 deg
SCRIPT ERROR: Assertion failed.
ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE (x5)
ERROR: 8 resources still in use at exit (run with --verbose for details). (x5)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit. (x5)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit. (x5)
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit. (x5)
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit. (x5)
ERROR: 2 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
ERROR: 5 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit. (x2)
ERROR: 7 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
ERROR: 32 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```

### FAIL bot_six_runner_gunner_test exit=1 810.0s
```
the test exited with code 1
ERROR: Parameter "material" is null.
ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE (x4)
ERROR: 8 resources still in use at exit (run with --verbose for details). (x4)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit. (x4)
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit. (x4)
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit. (x4)
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit. (x4)
ERROR: 7 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit. (x2)
ERROR: 5 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit. (x2)
[runner_gunner seed 1 no script errors] ["ERROR: Parameter \"material\" is null."] -> FAIL
```

### FAIL death_summary_loop_test exit=1 53.9s
```
the test exited with code 1
[every row keys an attack row or a named source] waking_bite, waking_fall, waking_broom -> FAIL
ERROR: Parameter "material" is null. (x2)
```

### FAIL threat_sites_test exit=1 40.4s
```
the test exited with code 1
[explicit type at every site] 84 creation sites in combat and boss, each naming its type: { "res://src/combat/ballast_heavy.gd": ["LANE", "INSTANT"], "res://src/combat/bola_thrower.gd": ["PROJECTILE"], "res://src/combat/boom_tender.gd": ["LANE"], "res://src/combat/burrower.gd": ["LANE", "INSTANT"], "res://src/combat/cable_crew.gd": ["LANE"], "res://src/combat/caisson_rig.gd": ["INSTANT"], "res://src/combat/catch_trap.gd": ["INSTANT"], "res://src/combat/chaser.gd": ["LANE"], "res://src/combat/deflector.gd": ["LANE"], "res://src/combat/dispatcher.gd": ["PROJECTILE"], "res://src/combat/drill_crew.gd": ["LANE", "INSTANT"], "res://src/combat/enemy.gd": ["threat_type", "threat_type", "affix lane", "affix ring"], "res://src/combat/foreman.gd": ["INSTANT"], "res://src/combat/gap_net.gd": ["LANE"], "res://src/combat/gyro_jammer.gd": ["INSTANT"], "res://src/combat/jolt_layer.gd": ["LANE", "INSTANT"], "res://src/combat/kite_drone.gd": ["LANE", "INSTANT"], "res://src/combat/lamp_swarm.gd": ["LANE", "WAVE"], "res://src/combat/line_cutter.gd": ["LANE", "PROJECTILE"], "res://src/combat/mag_trapper.gd": ["INSTANT", "INSTANT"], "res://src/combat/mind_hand.gd": ["LANE"], "res://src/combat/miniboss.gd": ["INSTANT", "LANE"], "res://src/combat/netcaster.gd": ["INSTANT"], "res://src/combat/pit_jaw.gd": ["PROJECTILE", "INSTANT"], "res://src/combat/plated_brute.gd": ["INSTANT", "LANE", "INSTANT", "LANE", "INSTANT", "INSTANT", "INSTANT", "LANE", "INSTANT"], "res://src/combat/projectile.gd": ["PROJECTILE"], "res://src/combat/prop_crew.gd": ["INSTANT"], "res://src/combat/ramp_flipper.gd": ["INSTANT"], "res://src/combat/reactor_relic.gd": ["INSTANT"], "res://src/combat/rogue.gd": ["LANE", "LANE", "PROJECTILE", "PROJECTILE", "INSTANT"], "res://src/combat/rogue_fisher.gd": ["PROJECTILE"], "res://src/combat/silt_boil.gd": ["INSTANT"], "res://src/combat/splitter_pod.gd": ["INSTANT"], "res://src/combat/swarm_remnant.gd": ["LANE"], "res://src/combat/swatter.gd": ["INSTANT"], "res://src/combat/warden.gd": ["LANE", "INSTANT", "INSTANT", "INSTANT", "INSTANT", "INSTANT"], "res://src/combat/warden_islands.gd": ["LANE", "INSTANT"], "res://src/boss/arena_attacks.gd": ["descriptor", "descriptor", "descriptor"], "res://src/boss/boss.gd": ["INSTANT", "LANE", "WAVE", "INSTANT", "INSTANT", "INSTANT", "LANE", "LANE"], "res://src/boss/brindle_works.gd": ["INSTANT", "INSTANT"], "res://src/boss/waking.gd": ["INSTANT", "INSTANT", "WAVE"] } -> FAIL
[explicit type in every descriptor] each hazard descriptor names its type: { "res://src/boss/mind_attacks.gd": ["LANE", "LANE", "INSTANT", "WAVE", "LANE"] } -> FAIL
[boss attacks tagged] Brindle's hazards carry their audited types { "crane": "WAVE", "slag": "INSTANT", "charge": "LANE" }, each attack in group threat and the amber drone pad out of it: true -> FAIL
```

### FAIL tom2_mob_animations_test exit=1 40.8s
```
the test exited with code 1
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
```

### FAIL build_compaction_test exit=1 36.5s
```
the test exited with code 1
[Hoberman shell grows, collider stays fixed] heft class 3: shell scale 1.00 -> 1.00; collider radius 1.00 m -> FAIL
```

### FAIL authored_nemesis_packs_test exit=1 4.5s
```
the test exited with code 1
[alpha: stage 3 (world 2): pylon_engineer has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_linked:false", "dig_shift:false", "dig_jaws:false", "dig_rig:false", "dig_dispatch:false"] -> FAIL
[alpha: stage 3 (world 2): tarn has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_linked:false", "dig_shift:false", "dig_jaws:false", "dig_rig:false", "dig_dispatch:false"] -> FAIL
[alpha: stage 3 (world 2): tally has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_linked:false", "dig_shift:false", "dig_jaws:false", "dig_rig:false", "dig_dispatch:false"] -> FAIL
[alpha: stage 3 (world 2): line_splicer has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_linked:false", "dig_shift:false", "dig_jaws:false", "dig_rig:false", "dig_dispatch:false"] -> FAIL
[alpha: stage 4 (world 2): pylon_engineer has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_crew:false", "deep_linked:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[alpha: stage 4 (world 2): tarn has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_crew:false", "deep_linked:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[alpha: stage 4 (world 2): tally has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_crew:false", "deep_linked:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[alpha: stage 4 (world 2): line_splicer has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_crew:false", "deep_linked:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[alpha: stage 5 (world 3): pylon_engineer has a pressing and a sparing pack] ["draft_cut:false", "draft_anchor:false", "draft_kites:false", "draft_linked:false", "draft_plate:false", "draft_dispatch:false", "plate_press_draft:false"] -> FAIL
[alpha: stage 5 (world 3): runner_gunner has a pressing and a sparing pack] ["draft_cut:false", "draft_anchor:false", "draft_kites:false", "draft_linked:false", "draft_plate:false", "draft_dispatch:false", "plate_press_draft:false"] -> FAIL
[alpha: stage 5 (world 3): tarn has a pressing and a sparing pack] ["draft_cut:true", "draft_anchor:true", "draft_kites:true", "draft_linked:true", "draft_plate:true", "draft_dispatch:true", "plate_press_draft:true"] -> FAIL
[alpha: stage 5 (world 3): line_splicer has a pressing and a sparing pack] ["draft_cut:true", "draft_anchor:true", "draft_kites:true", "draft_linked:true", "draft_plate:true", "draft_dispatch:true", "plate_press_draft:true"] -> FAIL
[alpha: stage 6 (world 3): pylon_engineer has a pressing and a sparing pack] ["crown_cut:false", "crown_anchor:false", "crown_kites:false", "crown_linked:false", "crown_guard:false", "crown_trap:false", "plate_press_crown:false"] -> FAIL
[alpha: stage 6 (world 3): runner_gunner has a pressing and a sparing pack] ["crown_cut:false", "crown_anchor:false", "crown_kites:false", "crown_linked:false", "crown_guard:false", "crown_trap:false", "plate_press_crown:false"] -> FAIL
[alpha: stage 6 (world 3): tarn has a pressing and a sparing pack] ["crown_cut:true", "crown_anchor:true", "crown_kites:true", "crown_linked:true", "crown_guard:true", "crown_trap:true", "plate_press_crown:true"] -> FAIL
[alpha: stage 6 (world 3): line_splicer has a pressing and a sparing pack] ["crown_cut:true", "crown_anchor:true", "crown_kites:true", "crown_linked:true", "crown_guard:true", "crown_trap:true", "plate_press_crown:true"] -> FAIL
[alpha: stage 3 has a Linker or Splitter pack]  -> FAIL
[alpha: stage 4 has a Linker or Splitter pack]  -> FAIL
[alpha: stage 5 has a Linker or Splitter pack]  -> FAIL
[alpha: stage 6 has a Linker or Splitter pack]  -> FAIL
[alpha: the Splitter is in packs of stages 3 and 4 (0)]  -> FAIL
[alpha: stage 5 plate_press kinds] got ["anchor_crew", "line_cutter", "line_cutter"], want ["plated_brute", "swatter"] -> FAIL
[alpha: stage 5 plate_press presses pylon_engineer]  -> FAIL
[alpha: stage 5 plate_press spares tarn]  -> FAIL
[alpha: stage 6 plate_press kinds] got ["ballast_heavy", "line_cutter", "line_cutter"], want ["plated_brute", "swatter"] -> FAIL
[alpha: stage 6 plate_press presses pylon_engineer]  -> FAIL
[alpha: stage 6 plate_press presses tally]  -> FAIL
[alpha: stage 6 plate_press spares tarn]  -> FAIL
[alpha: the shipped stage 5 table passes that check]  -> FAIL
[park: stage 3 (world 2): pylon_engineer has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_split:false", "dig_linked:false", "dig_shift:false", "dig_guard:false", "dig_dispatch:false"] -> FAIL
[park: stage 3 (world 2): tarn has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_split:false", "dig_linked:false", "dig_shift:false", "dig_guard:false", "dig_dispatch:false"] -> FAIL
[park: stage 3 (world 2): tally has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_split:false", "dig_linked:false", "dig_shift:false", "dig_guard:false", "dig_dispatch:false"] -> FAIL
[park: stage 3 (world 2): line_splicer has a pressing and a sparing pack] ["dig_shallow:false", "dig_bore:false", "dig_lamps:false", "dig_split:false", "dig_linked:false", "dig_shift:false", "dig_guard:false", "dig_dispatch:false"] -> FAIL
[park: stage 4 (world 2): pylon_engineer has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_linked:false", "deep_crew:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[park: stage 4 (world 2): tarn has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_linked:false", "deep_crew:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[park: stage 4 (world 2): tally has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_linked:false", "deep_crew:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[park: stage 4 (world 2): line_splicer has a pressing and a sparing pack] ["deep_bore:false", "deep_lamps:false", "deep_linked:false", "deep_crew:false", "deep_shift:false", "deep_jaws:false", "deep_guard:false", "deep_haul:false"] -> FAIL
[park: stage 5 (world 3): pylon_engineer has a pressing and a sparing pack] ["draft_cut:false", "draft_anchor:false", "draft_kites:false", "draft_linked:false", "draft_guard:false", "draft_dispatch:false", "draft_shift:false"] -> FAIL
[park: stage 5 (world 3): runner_gunner has a pressing and a sparing pack] ["draft_cut:false", "draft_anchor:false", "draft_kites:false", "draft_linked:false", "draft_guard:false", "draft_dispatch:false", "draft_shift:false"] -> FAIL
[park: stage 5 (world 3): tarn has a pressing and a sparing pack] ["draft_cut:true", "draft_anchor:true", "draft_kites:true", "draft_linked:true", "draft_guard:true", "draft_dispatch:true", "draft_shift:true"] -> FAIL
[park: stage 5 (world 3): line_splicer has a pressing and a sparing pack] ["draft_cut:true", "draft_anchor:true", "draft_kites:true", "draft_linked:true", "draft_guard:true", "draft_dispatch:true", "draft_shift:true"] -> FAIL
[park: stage 6 (world 3): pylon_engineer has a pressing and a sparing pack] ["crown_cut:false", "crown_anchor:false", "crown_kites:false", "crown_linked:false", "crown_guard:false", "crown_shift:false", "crown_sweep:false", "crown_wall:false"] -> FAIL
[park: stage 6 (world 3): runner_gunner has a pressing and a sparing pack] ["crown_cut:false", "crown_anchor:false", "crown_kites:false", "crown_linked:false", "crown_guard:false", "crown_shift:false", "crown_sweep:false", "crown_wall:false"] -> FAIL
[park: stage 6 (world 3): line_splicer has a pressing and a sparing pack] ["crown_cut:true", "crown_anchor:true", "crown_kites:true", "crown_linked:true", "crown_guard:true", "crown_shift:true", "crown_sweep:true", "crown_wall:true"] -> FAIL
[park: stage 3 has a Linker or Splitter pack]  -> FAIL
[park: stage 4 has a Linker or Splitter pack]  -> FAIL
[park: stage 5 has a Linker or Splitter pack]  -> FAIL
[park: stage 6 has a Linker or Splitter pack]  -> FAIL
[park: the Splitter is in packs of stages 3 and 4 (0)]  -> FAIL
[park: stage 5 presses pylon_engineer via biome-aligned deflector pack]  -> FAIL
[park: stage 6 presses pylon_engineer via biome-aligned deflector pack]  -> FAIL
[stage 3: park restores linker pack]  -> FAIL
[stage 4: park restores linker pack]  -> FAIL
[stage 5: park restores linker pack]  -> FAIL
[stage 6: park restores linker pack]  -> FAIL
```

## The 3 with extra error lines

### FAIL combat_codex_test exit=0 49.0s
```
ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE
ERROR: 8 resources still in use at exit (run with --verbose for details).
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
ERROR: 1 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```

### FAIL enemy_drill_crew_test exit=0 36.2s
```
ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE
ERROR: 8 resources still in use at exit (run with --verbose for details).
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
ERROR: 2 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```

### FAIL spawn_warm_test exit=0 17.0s
```
ERROR: Parameter "material" is null. (x4)
```

## The 94 red only for the library

Failing lines, the same for each:
```
the test printed an error line
ERROR: Can't open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
```

- FAIL traversal_measure_test exit=0 155.7s
- FAIL mind_fight_test exit=0 122.3s
- FAIL on_the_hook_test exit=0 123.8s
- FAIL warden_fall_clear_test exit=0 175.5s
- FAIL boss_codex_detectors_test exit=0 103.8s
- FAIL enemies_per_world_test exit=0 85.7s
- FAIL ram_cage_test exit=0 93.7s
- FAIL find_in_fight_test exit=0 74.8s
- FAIL discovery_skill_bar_test exit=0 64.7s
- FAIL craft_turn_tarn_test exit=0 70.4s
- FAIL boss_cues_fight_test exit=0 64.6s
- FAIL ui_achievements_page_test exit=0 61.7s
- FAIL crowd_replay_test exit=0 94.8s
- FAIL warden_ultimate_cut_short_roam_test exit=0 83.5s
- FAIL hook_rack_test exit=0 61.0s
- FAIL brindle_aim_test exit=0 76.1s
- FAIL ball_look_saves_test exit=0 131.2s
- FAIL build_parts_test exit=0 43.2s
- FAIL enemy_motion_test exit=0 50.7s
- FAIL ui_objective_board_test exit=0 66.0s
- FAIL char_combat_test exit=0 61.5s
- FAIL worn_part_aim_test exit=0 64.1s
- FAIL summary_rows_test exit=0 84.7s
- FAIL own_fx_cover_test exit=0 63.9s
- FAIL speed_bank_test exit=0 15.1s
- FAIL cog_ui_test exit=0 56.7s
- FAIL wall_grip_test exit=0 19.8s
- FAIL camp_ring_test exit=0 50.0s
- FAIL breach_plate_test exit=0 45.3s
- FAIL warden_counter_pulse_test exit=0 38.1s
- FAIL boss_fixwave_test exit=0 40.5s
- FAIL moment_voices_test exit=0 37.0s
- FAIL world_stages_test exit=0 44.2s
- FAIL screens_first_last_test exit=0 47.9s
- FAIL park_recipes_bowls_test exit=0 15.8s
- FAIL crane_load_no_target_test exit=0 58.1s
- FAIL accretion_jackpot_test exit=0 54.4s
- FAIL world_cache_test exit=0 46.4s
- FAIL park_rescue_test exit=0 55.1s
- FAIL world_lod_and_boss_regression_test exit=0 55.7s
- FAIL director_nemesis_test exit=0 41.5s
- FAIL destructibles_hooks_test exit=0 38.9s
- FAIL world_one_mass_s_test exit=0 39.1s
- FAIL tom_cockpit_snap_test exit=0 38.9s
- FAIL warden_posture_point_test exit=0 41.2s
- FAIL loading_screen_input_test exit=0 40.0s
- FAIL exp04_grapple_sling_test exit=0 48.8s
- FAIL alpha_retry_continue_test exit=0 51.3s
- FAIL rivet_full_cut_late_test exit=0 34.5s
- FAIL waking_fight_test exit=0 47.9s
- FAIL ui_class_card_test exit=0 45.6s
- FAIL active_lift_pulse_test exit=0 43.8s
- FAIL tom2_boss_warden_phases_test exit=0 43.4s
- FAIL dress_spl_assets_test exit=0 15.3s
- FAIL input_buffer_responsiveness_test exit=0 46.8s
- FAIL enemy_dispatcher_flush_test exit=0 44.7s
- FAIL harpoon_shot_bite_range_test exit=0 41.5s
- FAIL relics_per_world_test exit=0 45.8s
- FAIL horde_correctness_regression_test exit=0 39.9s
- FAIL combat_cap_test exit=0 43.6s
- FAIL flash_comfort_test exit=0 40.1s
- FAIL aim_mark_mount_test exit=0 40.7s
- FAIL flume_side_spots_test exit=0 44.8s
- FAIL exp02_hitstop_test exit=0 44.2s
- FAIL active_offers_test exit=0 39.0s
- FAIL boot_preload_defer_test exit=0 38.8s
- FAIL arena_vx8_test exit=0 37.0s
- FAIL bot_brindle_rings_test exit=0 35.5s
- FAIL activities_route_incentives_test exit=0 36.4s
- FAIL line_skill_hook_test exit=0 38.7s
- FAIL line_director_test exit=0 7.1s
- FAIL build_synergy_test exit=0 36.5s
- FAIL holds_hook_out_live_test exit=0 38.7s
- FAIL lantern_beacon_clearance_test exit=0 35.2s
- FAIL challenge_dials_stage_test exit=0 36.1s
- FAIL combat_bughunt_test exit=0 40.4s
- FAIL movement_bughunt_test exit=0 4.1s
- FAIL presentation_audio_test exit=0 39.6s
- FAIL park_recipes_test exit=0 6.1s
- FAIL combat_crush_veto_test exit=0 36.6s
- FAIL world_one_ktree_test exit=0 36.1s
- FAIL set_piece_lines_test exit=0 3.7s
- FAIL pilot_vault_test exit=0 13.7s
- FAIL outfit_art_test exit=0 11.8s
- FAIL kit_art_test exit=0 0.8s
- FAIL warden_mind_asset_test exit=0 0.5s
- FAIL warden_swarm_asset_test exit=0 6.2s
- FAIL choice_art_test exit=0 4.3s
- FAIL cosmetic_trail_allocation_test exit=0 10.0s
- FAIL exp_morph_outline_test exit=0 1.6s
- FAIL run_facts_test exit=0 5.3s
- FAIL dress_mnd_assets_test exit=0 0.3s
- FAIL rarity_ladder_test exit=0 5.3s
- FAIL exp08_w2_contrast_test exit=0 15.9s
