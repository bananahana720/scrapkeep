import not clean (second pass SIGABRT in both trees; 4964 and 4973 imported files, no stamp)

# Long tests, part a

No game or test file changed on this branch. Tested ffc5f728 ("mine") against accca08c ("control"). All 34 runs finished.

**mine red where control is green**
- `stop_threat`: 3 of 48 checks. "death comes 7 to 9 s after the first hit" got -1.00 s at 60, 90 and 120 Hz (8 to 10 hits). Control: 7.8 to 9.0 s, 14 to 15 hits.
- `harpoon_rebound_cut`, 3 of 3 runs: script error at test line 143, the hooked machine is already freed. The log still says PASS and exits 0, but the stomp check after it never runs.
- `landing_shockwave`, run 3 only: same kind of error at line 166. 6 of 7 checks ran. Runs 1 and 2 are green.

All other `mine` runs are green, including `attack_body_push` and `attack_budget`.

**Limits**
- Control tests that stop on a parse error (`harpoon_break`, `lone_attack`, `ram_survivor`, `taking_turns`) say nothing about old behaviour.
- Where control already had a test file, it ran its own version.
- `horde_stepper` did not load, so crowd tests used the slower script path.
- Causes were not investigated.

## result.txt

```
control RED attack_body_push exit 1, script errors 1, 176 s: 
ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1607 (rogue_crane) shape 2 at (0.052606, 4.45477, -39.75291), 64.39 m/s, step 2776 travel (0.012771, 0.001038, -0.00275) m turn 4.64 deg
   at: push_error (core/variant/variant_utility.cpp:1023)
       [0] verify (res://src/movement/solid_watch.gd:35)
       [1] _integrate_forces (res://src/movement/rigid_ball.gd:187)
SCRIPT ERROR: Assertion failed.
          at: _integrate_forces (res://src/movement/rigid_ball.gd:187)
              [0] _integrate_forces (res://src/movement/rigid_ball.gd:187)
control GREEN attack_budget exit 0, script errors 0, 326 s: attack_budget_test: PASS (24 checks)
control GREEN fight_attackers exit 0, script errors 0, 424 s: fight_attackers_test: PASS (16 checks)
control RED harpoon_break exit 1, script errors 8, 1 s: 
SCRIPT ERROR: Parse Error: Cannot find member "BREAK_SPEED" in base "res://src/movement/player_ball.gd".
          at: GDScript::reload (res://tests/harpoon_break_test.gd:13)
SCRIPT ERROR: Parse Error: Assigned value for constant "SPEEDS" isn't a constant expression.
          at: GDScript::reload (res://tests/harpoon_break_test.gd:13)
SCRIPT ERROR: Parse Error: Identifier "Roster" not declared in the current scope.
          at: GDScript::reload (res://tests/harpoon_break_test.gd:33)
SCRIPT ERROR: Parse Error: Cannot infer the type of "kinds" variable because the value doesn't have a set type.
          at: GDScript::reload (res://tests/harpoon_break_test.gd:33)
SCRIPT ERROR: Parse Error: Identifier "Roster" not declared in the current scope.
          at: GDScript::reload (res://tests/harpoon_break_test.gd:37)
SCRIPT ERROR: Parse Error: Identifier "Roster" not declared in the current scope.
          at: GDScript::reload (res://tests/harpoon_break_test.gd:59)
control GREEN harpoon_rebound_cut:1 exit 0, script errors 0, 59 s: harpoon_rebound_cut_test: PASS
control GREEN harpoon_rebound_cut:2 exit 0, script errors 0, 51 s: harpoon_rebound_cut_test: PASS
control GREEN harpoon_rebound_cut:3 exit 0, script errors 0, 59 s: harpoon_rebound_cut_test: PASS
control GREEN hurt_steps exit 0, script errors 0, 37 s: hurt_steps_test: PASS (43 checks)
control GREEN landing_shockwave:1 exit 0, script errors 0, 61 s: landing_shockwave_test: PASS
control GREEN landing_shockwave:2 exit 0, script errors 0, 54 s: landing_shockwave_test: PASS
control GREEN landing_shockwave:3 exit 0, script errors 0, 58 s: landing_shockwave_test: PASS
control RED lone_attack exit 1, script errors 1, 0 s: 
SCRIPT ERROR: Parse Error: Cannot find member "YARD_TABLE" in base "res://src/game.gd".
          at: GDScript::reload (res://tests/lone_attack_test.gd:54)
ERROR: Failed to load script "res://tests/lone_attack_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
control RED ram_finishes exit 1, script errors 0, 266 s: ram_finishes_test: FAIL (25 of 85 checks)
control RED ram_survivor exit 1, script errors 2, 1 s: 
SCRIPT ERROR: Parse Error: Static function "light()" not found in base "res://src/movement/grip.gd".
          at: GDScript::reload (res://tests/ram_survivor_test.gd:234)
SCRIPT ERROR: Parse Error: Static function "light()" not found in base "res://src/movement/grip.gd".
          at: GDScript::reload (res://tests/ram_survivor_test.gd:237)
ERROR: Failed to load script "res://tests/ram_survivor_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
control RED slow_gap exit 1, script errors 0, 3 s: slow_gap_test: FAIL (1 of 24 checks)
control GREEN stop_threat exit 0, script errors 0, 308 s: stop_threat_test: PASS (48 checks)
control RED taking_turns exit 1, script errors 4, 1 s: 
SCRIPT ERROR: Parse Error: Preload file "res://src/combat/pack_mind.gd" does not exist.
          at: GDScript::reload (res://tests/taking_turns_test.gd:21)
SCRIPT ERROR: Parse Error: Cannot infer the type of "PackMind" constant because the value doesn't have a set type.
          at: GDScript::reload (res://tests/taking_turns_test.gd:21)
SCRIPT ERROR: Parse Error: Cannot find member "YARD_TABLE" in base "res://src/game.gd".
          at: GDScript::reload (res://tests/taking_turns_test.gd:87)
SCRIPT ERROR: Parse Error: Cannot find member "MARKS_OF_A_PACK" in base "res://src/combat/attack_budget.gd".
          at: GDScript::reload (res://tests/taking_turns_test.gd:175)
ERROR: Failed to load script "res://tests/taking_turns_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
mine GREEN attack_body_push exit 0, script errors 0, 978 s: attack_body_push_test: PASS (139 checks)
mine GREEN attack_budget exit 0, script errors 0, 338 s: attack_budget_test: PASS (25 checks)
mine GREEN fight_attackers exit 0, script errors 0, 421 s: fight_attackers_test: PASS (16 checks)
mine GREEN harpoon_break exit 0, script errors 0, 176 s: harpoon_break_test: PASS
mine RED harpoon_rebound_cut:1 exit 0, script errors 1, 58 s: harpoon_rebound_cut_test: PASS
SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
          at: _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [0] _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [1] _sim (res://tests/harpoon_rebound_cut_test.gd:35)
mine RED harpoon_rebound_cut:2 exit 0, script errors 1, 56 s: harpoon_rebound_cut_test: PASS
SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
          at: _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [0] _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [1] _sim (res://tests/harpoon_rebound_cut_test.gd:35)
mine RED harpoon_rebound_cut:3 exit 0, script errors 1, 53 s: harpoon_rebound_cut_test: PASS
SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
          at: _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [0] _stomp_through (res://tests/harpoon_rebound_cut_test.gd:143)
              [1] _sim (res://tests/harpoon_rebound_cut_test.gd:35)
mine GREEN hurt_steps exit 0, script errors 0, 37 s: hurt_steps_test: PASS (43 checks)
mine GREEN landing_shockwave:1 exit 0, script errors 0, 58 s: landing_shockwave_test: PASS
mine GREEN landing_shockwave:2 exit 0, script errors 0, 60 s: landing_shockwave_test: PASS
mine RED landing_shockwave:3 exit 0, script errors 1, 58 s: landing_shockwave_test: PASS
SCRIPT ERROR: Invalid type in function '_kinds' in base 'SceneTree (landing_shockwave_test.gd)'. The Object-derived class of argument 1 (previously freed) is not a subclass of the expected argument cl
          at: _slam_on_chaser (res://tests/landing_shockwave_test.gd:166)
              [0] _slam_on_chaser (res://tests/landing_shockwave_test.gd:166)
              [1] _sim (res://tests/landing_shockwave_test.gd:43)
mine GREEN lone_attack exit 0, script errors 0, 1374 s: lone_attack_test: PASS (8 checks)
mine GREEN ram_finishes exit 0, script errors 0, 234 s: ram_finishes_test: PASS (85 checks)
mine GREEN ram_survivor exit 0, script errors 0, 128 s: ram_survivor_test: PASS (49 checks)
mine GREEN slow_gap exit 0, script errors 0, 1 s: slow_gap_test: PASS (24 checks)
mine RED stop_threat exit 1, script errors 0, 420 s: stop_threat_test: FAIL (3 of 48 checks)
mine GREEN taking_turns exit 0, script errors 0, 1361 s: taking_turns_test: PASS (49 checks)
copied to the control: attack_body_push
copied to the control: taking_turns
copied to the control: harpoon_break
copied to the control: slow_gap
copied to the control: ram_survivor
copied to the control: lone_attack
copied to the control: ram_finishes
== harpoon_rebound_cut:1: < only mine, > only control, same 0
< SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
== harpoon_rebound_cut:2: < only mine, > only control, same 0
< SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
== landing_shockwave:3: < only mine, > only control, same 0
< SCRIPT ERROR: Invalid type in function '_kinds' in base 'SceneTree (landing_shockwave_test.gd)'. The Object-derived class of argument 1 (previously freed) is not a subclass of the expected argument class.
== harpoon_rebound_cut:3: < only mine, > only control, same 0
< SCRIPT ERROR: Invalid access to property or key 'global_position' on a base object of type 'previously freed'.
== stop_threat: < only mine, > only control, same 0
< [120 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 8 hits -> FAIL
< [60 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 10 hits -> FAIL
< [90 Hz: death comes 7 to 9 s after the first hit] -1.00 s, 9 hits -> FAIL
```
