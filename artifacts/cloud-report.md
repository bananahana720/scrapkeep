# Headless tests on ce8eddd7d2

**Ran 115 of 115. Runner verdicts: 0 PASS, 115 FAIL. Without a verdict: none.**

Every test FAILs because the native `horde_stepper` library needs GLIBC 2.43 and this VM has 2.39; the runner counts its `ERROR` lines as red. By the worker file's rule (exit 0, no `SCRIPT ERROR`), **94 would be green and 21 are red.** Of those green ones, 91 show only the library lines and 3 show other engine `ERROR` lines too.

No game file or test changed. Log: `artifacts/cloud-log.txt`.

**Workaround to know about:** the import never exited cleanly. Godot crashed at editor shutdown (SIGABRT; SIGSEGV under gdb) every time, so the runner would have run nothing. All 4965 imported assets with outputs were present and matched their sources, so I wrote the import stamp with `writeImportStamp`. The log's `import exit=0 (cached)` lines come from that stamp, not from a clean import.

**Not proven:** anything on the native crowd path (the script path ran); why the 21 fail, or whether they also fail on another machine or commit; pictures, sound, frame times.

**Open:** the shutdown crash; the library's GLIBC need on this VM.

## The 21 red tests (library lines left out)

### contact_orders_all_test
```
FAIL sketches/core-loop res://tests/contact_orders_all_test.gd exit=1 333.6s
failing lines (0 checks passed, 6 failed):
  >> the test exited with code 1
  >> ERROR: Required virtual method PhysicsDirectBodyState3DExtension::_get_contact_collider_shape must be overridden before calling.
  >> [determinism: same order twice, only the pinned noise fields differ] 1171 keys, 7 differ, not pinned: ["kit.look_from", "kit.shown_tick"] -> FAIL
  >> [same state block: heavy+heavy] 2 orders ran, 1 differ from the first; first differing order [1, 0], fields: ["kit.look_from: (-62.000, 55.546, -162.201) vs (-62.000, 55.475, -162.157)", "kit.shown_tick: 218 vs 291"] -> FAIL
  >> [same state block: heavy+kill+pickup] 6 orders ran, 5 differ from the first; first differing order [0, 2, 1], fields: ["kit.look_from: (-62.000, 55.504, -162.171) vs (-62.000, 55.584, -162.220)", "kit.shown_tick: 363 vs 437"] -> FAIL
  >> [same state block: heavy+heavy+stomp] 6 orders ran, 5 differ from the first; first differing order [0, 2, 1], fields: ["kit.look_from: (-62.000, 55.448, -162.135) vs (-62.000, 55.378, -162.092)", "kit.shown_tick: 802 vs 875"] -> FAIL
  >> [same state block: heavy+heavy+kill+hit] 24 orders ran, 23 differ from the first; first differing order [0, 1, 3, 2], fields: ["kit.look_from: (-62.000, 55.439, -162.131) vs (-62.000, 55.545, -162.198)", "kit.shown_tick: 1240 vs 1313"] -> FAIL
  >> [same state block: stomp+kill+soft+hazard] 24 orders ran, 23 differ from the first; first differing order [0, 1, 3, 2], fields: ["events (multiset): [\"enemy.died [\\\"(-60.142, 47.618, -151.329)\\\",3]\", \"events.enemy_killed [\\\"chaser\\\",\\\"(-60.142, 47.618, -151.329)\\\",3]\", vs [\"enemy.died [\\\"(-60.142, 47.618, -151.329)\\\",3]\", \"events.enemy_killed [\\\"chaser\\\",\\\"(-60.142, 47.618, -151.329)\\\",3]\",", "kit.look_from: (-62.000, 55.682, -162.297) vs (-62.000, 55.348, -162.076)", "kit.shown_tick: 2992 vs 3064"] -> FAIL
```

### spine_worlds_test
```
FAIL sketches/core-loop res://tests/spine_worlds_test.gd exit=1 161.9s
failing lines (16 checks passed, 7 failed):
  >> the test exited with code 1
  >> [timeout] scenario 2 stalled in boss at stage 2 -> FAIL
  >> [three: world_entered] got [1, 2], want [1, 2, 3] -> FAIL
  >> [three: order] got ["world 1", "stage 1", "arena", "world 2", "stage 2", "arena"], want ["world 1", "stage 1", "arena", "world 2", "stage 2", "arena", "world 3", "stage 3", "arena"] -> FAIL
  >> [three: Brindle ends world one, the Waking and the Mind worlds two and three] got ["boss.gd", "waking.gd"], want ["boss.gd", "waking.gd", "mind.gd"] -> FAIL
  >> [three: each stub Warden lost its four chunks] got [0, 0], want [0, 4, 4] -> FAIL
  >> [three: three bosses defeated] got 1, want 3 -> FAIL
  >> [three: run ends won in the summary] ended false, won false, state boss -> FAIL
```

### off_shift_test
```
FAIL sketches/core-loop res://tests/off_shift_test.gd exit=1 148.5s
failing lines (101 checks passed, 1 failed):
  >> the test exited with code 1
  >> [nothing of the lamp_swarm hangs about the ball] longest 0.34 s -> FAIL
```

### world_momentum_test
```
FAIL sketches/core-loop res://tests/world_momentum_test.gd exit=1 61.7s
failing lines (330 checks passed, 1 failed):
  >> the test exited with code 1
  >> [every place that pushes the ball is driven here] ["boss/waking.gd:_hurt", "combat/ball_sense.gd:sense", "combat/magnet_pile.gd:_carry_scrap", "dev/heat_yard.gd:_throw", "presentation/great_fight.gd:_throw", "world/contraptions.gd:step", "world/great_ball.gd:_place", "world/great_bout.gd:_place", "world/great_climb.gd:_place", "world/pit_props.gd:_push_clear", "world/throw_line.gd:_physics_process", "world/wish_thing.gd:_take", "world/world.gd:_lay_heat", "world/world.gd:_roll_great_ball"] -> FAIL
  >> ERROR: 1 resources still in use at exit (run with --verbose for details).
```

### run_tier_test
```
FAIL sketches/core-loop res://tests/run_tier_test.gd exit=1 496.0s
failing lines (3765 checks passed, 63 failed):
  >> the test exited with code 1
  >> [bit-identical schedule seed 1]  -> FAIL
  >> [bit-identical whole-run default seed 1]  -> FAIL
  >> [bit-identical schedule seed 0]  -> FAIL
  >> [bit-identical whole-run default seed 0]  -> FAIL
  >> [bit-identical schedule seed 2]  -> FAIL
  >> [bit-identical whole-run default seed 2]  -> FAIL
  >> [bit-identical schedule seed 3]  -> FAIL
  >> [bit-identical whole-run default seed 3]  -> FAIL
  >> [runtime child seed 0] exit=1 timeout=false -> FAIL
  >> [runtime child seed 1] exit=1 timeout=false -> FAIL
  >> [runtime child seed 2] exit=1 timeout=false -> FAIL
  >> [runtime child seed 3] exit=1 timeout=false -> FAIL
  >> [bit-identical schedule seed 7]  -> FAIL
  >> [bit-identical whole-run default seed 7]  -> FAIL
  >> [bit-identical schedule seed 4]  -> FAIL
  >> [bit-identical whole-run default seed 4]  -> FAIL
  >> [bit-identical schedule seed 5]  -> FAIL
  >> [bit-identical whole-run default seed 5]  -> FAIL
  >> [bit-identical schedule seed 6]  -> FAIL
  >> [bit-identical whole-run default seed 6]  -> FAIL
  >> [runtime child seed 4] exit=1 timeout=false -> FAIL
  >> [runtime child seed 5] exit=1 timeout=false -> FAIL
  >> [runtime child seed 6] exit=1 timeout=false -> FAIL
  >> [runtime child seed 7] exit=1 timeout=false -> FAIL
  >> [bit-identical schedule seed 11]  -> FAIL
  >> [bit-identical whole-run default seed 11]  -> FAIL
  >> [bit-identical schedule seed 10]  -> FAIL
  >> [bit-identical whole-run default seed 10]  -> FAIL
  >> [bit-identical schedule seed 8]  -> FAIL
  >> [bit-identical whole-run default seed 8]  -> FAIL
  >> [bit-identical schedule seed 9]  -> FAIL
  >> [bit-identical whole-run default seed 9]  -> FAIL
  >> [runtime child seed 8] exit=1 timeout=false -> FAIL
  >> [runtime child seed 9] exit=1 timeout=false -> FAIL
  >> [runtime child seed 10] exit=1 timeout=false -> FAIL
  >> [runtime child seed 11] exit=1 timeout=false -> FAIL
  >> [bit-identical schedule seed 15]  -> FAIL
  >> [bit-identical whole-run default seed 15]  -> FAIL
  >> [bit-identical schedule seed 12]  -> FAIL
  >> [bit-identical whole-run default seed 12]  -> FAIL
  >> [bit-identical schedule seed 14]  -> FAIL
  >> [bit-identical whole-run default seed 14]  -> FAIL
  >> [bit-identical schedule seed 13]  -> FAIL
  >> [bit-identical whole-run default seed 13]  -> FAIL
  >> [runtime child seed 12] exit=1 timeout=false -> FAIL
  >> [runtime child seed 13] exit=1 timeout=false -> FAIL
  >> [runtime child seed 14] exit=1 timeout=false -> FAIL
  >> [runtime child seed 15] exit=1 timeout=false -> FAIL
  >> [bit-identical schedule seed 18]  -> FAIL
  >> [bit-identical whole-run default seed 18]  -> FAIL
  >> [bit-identical schedule seed 19]  -> FAIL
  >> [bit-identical whole-run default seed 19]  -> FAIL
  >> [bit-identical schedule seed 17]  -> FAIL
  >> [bit-identical whole-run default seed 17]  -> FAIL
  >> [bit-identical schedule seed 16]  -> FAIL
  >> [bit-identical whole-run default seed 16]  -> FAIL
  >> [runtime child seed 16] exit=1 timeout=false -> FAIL
  >> ... 4 more failing lines (set SMOKE_LOG_DIR for the full output)
```

### attack_facts_enemy_test
```
FAIL sketches/core-loop res://tests/attack_facts_enemy_test.gd exit=1 40.0s
failing lines (10 checks passed, 3 failed):
  >> the test exited with code 1
  >> [chaser0_phases] phases ["windup", "strike", "cancelled"] -> FAIL
  >> [chaser1_phases] phases ["windup"] -> FAIL
  >> [overlap] 1 attacks open at once -> FAIL
  >> SCRIPT ERROR: Out of bounds get index '1' (on base: 'Array')
```

### horde_roster_test
```
FAIL sketches/core-loop res://tests/horde_roster_test.gd exit=1 39.9s
failing lines (34 checks passed, 3 failed):
  >> the test exited with code 1
  >> [A strike lights every rig on contact and survives a change of distance] ["rogue_crane"] -> FAIL
  >> [Every other rig hands off to one distance batch] ["rogue_crane"] -> FAIL
  >> [The three worlds keep their own painted silhouettes] [] -> FAIL
```

### bot_run_end_test
```
FAIL sketches/core-loop res://tests/bot_run_end_test.gd exit=1 411.6s
failing lines (0 checks passed, 0 failed):
  >> the test exited with code 1
  >> ERROR: Parameter "material" is null.
  >> SCRIPT ERROR: Invalid call. Nonexistent function 'step_lamps' in base 'Nil'.
```

### posture_bands_test
```
FAIL sketches/core-loop res://tests/posture_bands_test.gd exit=1 1194.4s
failing lines (4 checks passed, 0 failed):
  >> the test exited with code 1
  >> ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1679 (chaser) shape 0 at (6.202452, -6.900287, 120.4035), 87.91 m/s, step 3437 travel (0.921244, -0.000001, 0.324577) m turn 0.00 deg
  >> SCRIPT ERROR: Assertion failed.
```

### marks_stand_test
```
FAIL sketches/core-loop res://tests/marks_stand_test.gd exit=1 56.3s
failing lines (30 checks passed, 1 failed):
  >> the test exited with code 1
  >> [park_dam: every launcher sets the ball down on its target] got ["apron_overlook_geyser at (120.0, 22.0, 515.0)"], want [] -> FAIL
```

### light_lifetime_lint_test
```
FAIL sketches/core-loop res://tests/light_lifetime_lint_test.gd exit=1 41.2s
failing lines (17 checks passed, 0 failed):
  >> the test exited with code 1
  >> SCRIPT ERROR: Invalid assignment of property or key '_dropping' with value of type 'int' on a base object of type 'Node (waking.gd)'.
```

### arena_stands_camp_test
```
FAIL sketches/core-loop res://tests/arena_stands_camp_test.gd exit=1 40.8s
failing lines (65 checks passed, 1 failed):
  >> the test exited with code 1
  >> ERROR: Parameter "material" is null. (x2)
  >> [a new run cages the pilot again, scarf hidden]  -> FAIL
```

### enemy_contact_fit_test
```
FAIL sketches/core-loop res://tests/enemy_contact_fit_test.gd exit=1 43.9s
failing lines (209 checks passed, 14 failed):
  >> the test exited with code 1
  >> [chaser rolling contact] worst 0.494 m, drawn/solid 2.018/1.998 2.218/1.998 2.022/1.998 2.389/1.998 2.492/1.998 2.389/1.998 2.022/1.998 2.218/1.998 -> FAIL
  >> [mag_trapper rolling contact] worst 2.457 m, drawn/solid 2.710/3.999 2.473/3.365 2.134/1.824 3.234/1.798 4.255/1.798 3.234/1.798 2.134/1.824 2.473/3.365 -> FAIL
  >> [hooker rolling contact] worst 1.715 m, drawn/solid 2.492/1.798 2.374/1.798 1.967/1.798 2.292/1.798 3.513/1.798 2.292/1.798 1.967/2.178 2.659/1.798 -> FAIL
  >> [ramp_flipper rolling contact] worst 1.214 m, drawn/solid 3.012/1.798 2.446/1.798 2.780/1.798 2.789/1.798 2.194/1.798 2.789/1.798 2.780/1.798 2.446/1.798 -> FAIL
  >> ERROR: Parameter "material" is null.
  >> [drill_crew rolling contact] worst 0.875 m, drawn/solid 2.330/2.060 2.427/2.517 2.064/2.108 2.389/2.791 5.247/4.373 2.389/2.791 2.064/2.108 2.427/2.517 -> FAIL
  >> [lamp_swarm rolling contact] worst 0.661 m, drawn/solid 2.459/1.798 1.436/1.798 2.288/1.798 1.980/1.798 1.431/1.798 1.846/1.798 1.440/1.798 1.574/1.798 -> FAIL
  >> [mag_trapper crew rolling contact] worst 3.229 m, drawn/solid 3.293/5.045 2.982/4.042 2.539/2.077 3.797/2.077 5.306/2.077 3.797/2.077 2.539/2.077 2.982/4.042 -> FAIL
  >> [mag_trapper leader rolling contact] worst 3.921 m, drawn/solid 4.009/6.296 3.615/4.780 3.042/2.398 3.825/2.398 6.319/2.398 3.825/2.398 3.042/2.398 3.615/4.780 -> FAIL
  >> [hooker crew rolling contact] worst 1.844 m, drawn/solid 2.635/1.879 2.503/1.879 2.042/1.879 2.431/1.879 3.724/1.879 2.431/1.879 2.042/2.297 2.780/1.879 -> FAIL
  >> [hooker leader rolling contact] worst 1.931 m, drawn/solid 3.371/2.262 3.368/2.262 2.468/2.262 3.152/2.262 4.192/2.262 3.152/2.262 2.334/2.793 3.378/2.262 -> FAIL
  >> [drill_crew crew rolling contact] worst 1.378 m, drawn/solid 2.714/2.429 3.040/3.048 2.383/2.497 2.914/3.400 6.694/5.316 2.914/3.400 2.383/2.497 3.040/3.048 -> FAIL
  >> [drill_crew leader rolling contact] worst 3.543 m, drawn/solid 3.246/2.835 3.779/3.667 2.712/2.925 3.612/4.093 8.358/4.815 3.612/4.093 2.712/2.925 3.779/3.667 -> FAIL
  >> [prop_crew crew rolling contact] worst 0.283 m, drawn/solid 1.820/1.958 2.541/5.606 2.143/1.994 2.675/2.391 1.820/1.996 2.675/2.391 2.143/1.994 2.541/5.606 -> FAIL
  >> [prop_crew leader rolling contact] worst 0.487 m, drawn/solid 2.097/2.189 3.075/6.674 2.517/2.244 3.226/2.739 2.097/2.244 3.226/2.739 2.517/2.244 3.075/6.674 -> FAIL
```

### impact_families_test
```
FAIL sketches/core-loop res://tests/impact_families_test.gd exit=1 38.0s
failing lines (45 checks passed, 2 failed):
  >> the test exited with code 1
  >> [the Warden sheds its own collar on a posture break]  -> FAIL
  >> [the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
```

### ui_settings_pad_rebind_test
```
FAIL sketches/core-loop res://tests/ui_settings_pad_rebind_test.gd exit=1 32.9s
failing lines (46 checks passed, 1 failed):
  >> the test exited with code 1
  >> [the retry button is Taken too] text  -> FAIL
```

### machine_fx_test
```
FAIL sketches/core-loop res://tests/machine_fx_test.gd exit=1 36.4s
failing lines (42 checks passed, 1 failed):
  >> the test exited with code 1
  >> [machine pools sum to the pinned ceiling] 896 -> FAIL
```

### asset_registry_test
```
FAIL sketches/core-loop res://tests/asset_registry_test.gd exit=1 30.8s
failing lines (0 checks passed, 0 failed):
  >> the test exited with code 1
  >> FAIL res://assets/models/bosses/arena_bowl_foundry.glb 16788 vertices within 16000 (scenery)
  >> FAIL res://assets/models/camp/story/hole_cage_floor.glb 5 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/hole_card_wall.glb 4662 triangles within 2000 (prop)
  >> FAIL res://assets/models/camp/story/hole_card_wall.glb 7232 vertices within 4600 (prop)
  >> FAIL res://assets/models/camp/story/hole_card_wall.glb 7 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/hole_sailcloth.glb 2566 triangles within 2000 (prop)
  >> FAIL res://assets/models/camp/story/hole_sailcloth.glb 3 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/mine_lift_dismantled.glb 3840 triangles within 2000 (prop)
  >> FAIL res://assets/models/camp/story/mine_lift_dismantled.glb 4968 vertices within 4600 (prop)
  >> FAIL res://assets/models/camp/story/mine_lift_dismantled.glb 7 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/signal_horns.glb 3 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_button.glb 3 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_crumbs.glb 5 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_glove.glb 3 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_glove_big.glb 3 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_glove_post.glb 6 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_glove_post_lod1.glb 6 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_glove_post_lod2.glb 6 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_lunch_crate.glb 3172 triangles within 2000 (prop)
  >> FAIL res://assets/models/camp/story/trace_lunch_crate.glb 4728 vertices within 4600 (prop)
  >> FAIL res://assets/models/camp/story/trace_lunch_crate.glb 12 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_lunch_crate_lod1.glb 12 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_lunch_crate_lod2.glb 12 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_pencil.glb 4 draws within 2 (prop)
  >> FAIL res://assets/models/camp/story/trace_planks.glb 4 draws within 2 (prop)
  >> FAIL res://assets/models/dig/sinkhole_haulage.glb 5 draws within 3 (park_large)
  >> FAIL res://assets/models/park/drum_flap_sill.glb 3 draws within 2 (landform)
  >> FAIL res://assets/models/park/drum_flap_sill_lod1.glb 3 draws within 2 (detail)
  >> FAIL res://assets/models/park/drum_flap_sill_lod2.glb 3 draws within 2 (detail)
  >> FAIL res://assets/models/world_one/works_conveyor.glb 5 draws within 3 (park_large)
  >> FAIL res://assets/models/world_one/works_sluice.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_reeds_a.glb 5 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_a.glb 18852 triangles within 16000 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_a.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_a_arm.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_b.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_b_arm.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_c.glb 4 draws within 3 (park_large)
  >> FAIL res://assets/plants/w1_saguaro_young.glb 4 draws within 3 (park_large)
```

### rivet_geometry_watch_guard_test
```
FAIL sketches/core-loop res://tests/rivet_geometry_watch_guard_test.gd exit=1 18.6s
failing lines (28 checks passed, 1 failed):
  >> the test exited with code 1
  >> [park_crown seals every multi-owner ParkRecipes anchor field] big=0 unsealed=0 -> FAIL
```

### pilot_clips_rivet_test
```
FAIL sketches/core-loop res://tests/pilot_clips_rivet_test.gd exit=1 44.5s
failing lines (60 checks passed, 18 failed):
  >> the test exited with code 1
  >> [cast_special hands off at bone rest]  -> FAIL
  >> [cast_line hands off at bone rest]  -> FAIL
  >> [class_up hands off at bone rest]  -> FAIL
  >> [ult_ready hands off at bone rest]  -> FAIL
  >> [drop_land hands off at bone rest]  -> FAIL
  >> [big_cheer hands off at bone rest]  -> FAIL
  >> [wince hands off at bone rest]  -> FAIL
  >> [slump hands off at bone rest]  -> FAIL
  >> [phew hands off at bone rest]  -> FAIL
  >> [brace hands off at bone rest]  -> FAIL
  >> [heave hands off at bone rest]  -> FAIL
  >> [ult_recover hands off at bone rest]  -> FAIL
  >> [late ult_recover hands off at bone rest]  -> FAIL
  >> [cancel recovery hands off at bone rest]  -> FAIL
  >> [slam payoff hands off at bone rest]  -> FAIL
  >> [slam miss hands off at bone rest]  -> FAIL
  >> [queued ready hands off at bone rest]  -> FAIL
  >> [card unlock hands off at rest]  -> FAIL
```

### historical_timing_properties_test
```
FAIL sketches/core-loop res://tests/historical_timing_properties_test.gd exit=1 5.9s
failing lines (2 checks passed, 1 failed):
  >> the test exited with code 1
  >> SCRIPT ERROR: Invalid access to property or key 'state' on a base object of type 'RefCounted (Target)'.
  >> [Full warning and exactly one impact 60 Hz with -0.000000500 s margin]  -> FAIL
```

### weapon_ball_craft_test
```
FAIL sketches/core-loop res://tests/weapon_ball_craft_test.gd exit=1 13.2s
failing lines (66 checks passed, 1 failed):
  >> the test exited with code 1
  >> [all 6 pilots seat WeaponRigFx flush-bolted with zero interpenetration and >= 0.03 m GyroOuter lug clearance] min_cage=1.0859 pilot_gap=-0.1765(cutaway/pylon_engineer(rec=0.00):Yoke vs CraftBall/ball_sable/Hook/HookClaw) ring_gap=0.0081(cutaway/demolitions_caster(rec=0.00):PierceCollarClamp) internal_gap=0.0425(GyroOuter vs Strut_L(spin=0)) max_mount_gap=0.0540 -> FAIL
```

## Green by exit code, with other `ERROR` lines (3)

### maker_bonuses_test
```
FAIL sketches/core-loop res://tests/maker_bonuses_test.gd exit=0 50.8s
failing lines (33 checks passed, 0 failed):
  >> the test printed an error line
  >> ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE
  >> ERROR: 8 resources still in use at exit (run with --verbose for details).
  >> ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
  >> ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
  >> ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
  >> ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
  >> ERROR: 1 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```

### world1_loot_fixes_test
```
FAIL sketches/core-loop res://tests/world1_loot_fixes_test.gd exit=0 38.6s
failing lines (18 checks passed, 0 failed):
  >> the test printed an error line
  >> ERROR: Pages in use exist at exit in PagedAllocator: N20RasterizerSceneDummy21GeometryInstanceDummyE
  >> ERROR: 8 resources still in use at exit (run with --verbose for details).
  >> ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage13DummyMaterialE' were leaked at exit.
  >> ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.
  >> ERROR: 2 RID allocations of type 'N13RendererDummy9DummyMeshE' were leaked at exit.
  >> ERROR: 3 RID allocations of type 'PN13RendererDummy14TextureStorage12DummyTextureE' were leaked at exit.
  >> ERROR: 1 RID allocations of type 'N17RendererSceneCull8InstanceE' were leaked at exit.
```

### spine_arena_retry_test
```
FAIL sketches/core-loop res://tests/spine_arena_retry_test.gd exit=0 44.9s
failing lines (8 checks passed, 0 failed):
  >> the test printed an error line
  >> ERROR: Parameter "material" is null.
```

## Runner FAIL from the library lines only (91)

Each exited 0 with these failing lines:
```
  >> the test printed an error line
  >> ERROR: Can't open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: version `GLIBC_2.43' not found (required by /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so).
  >> ERROR: Can't open GDExtension dynamic library: 'res://native/horde_stepper/horde_stepper.gdextension'.
  >> ERROR: Error loading extension: 'res://native/horde_stepper/horde_stepper.gdextension'.
```
```
big_hit_test fight_places_test sink_roof_rest_test brindle_rider_hit_test activities_test
boss_momentum_test enemy_pit_jaw_test profile_unlock_sequence_test loop_bot_test
experimental_live_game_test enemy_splitter_test w45_combat_formal_fixes_test hunt_rules_test
highdraft_roster_test card_keys_test park_music_suspend_game_test ultimate_set_piece_test
futile_hit_marks_test enemy_dispatcher_test part_levels_test flourish_test flume_post_walls_test
camp_trial_test view_frame_test near_lens_warden_test launch_take_test harpoon_line_test
enemy_foreman_test overpowered_pays_test boss_flow_test tom_world_flourishes_test
w3_explore_overtime_camp_test mind_approach_test ui_menu_click_test tarn_set_piece_test
warden_glow_test windup_rows_test timed_door_test warden_sighted_step_test staged_menu_boot_test
stage_barge_test input_pad_test warden_variants_test warden_mind_brace_test
warden_meltdown_slag_test director_rows_test stage_callbacks_test archetype_synergies_elevation_test
run_lamps_test signal_lifetime_test monsoon_runoff_test lab_pockets_test growth_pays_test
status_marks_test fusion_pairing_test cosmetic_apply_test steer_at_speed_test w50_isaac_economy_test
hotwire_shell_held_test ground_slump_site_test pilot_reactions_test waking_mind_phase_preview_test
moment_watch_test bindings_table_test rib_cache_height_test seated_pose_test replay_guard_test
spine_heft_test risk_reward_distribution_test line_sound_test patch_relics_test sable_kit_test
discovery_burst_cogs_test first_draws_test ui_skill_bar_test companion_grows_test
achievement_roundtrip_test world_one_stree_test enemy_swarm_remnant_asset_test child_runs_home_test
camp_scrapbook_test teardown_material_test tree_safe_picks_test w50_story_arcs_test
cooldown_refund_test carrier_bank_solver_test pilot_baseline_ratio_test panels_stack_test
run_state_reset_contract_test dress_mwa_assets_test relics_data_test
```
