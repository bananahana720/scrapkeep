control RED attack_body_push exit 1, script errors 1, 176 s: 
ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1607 (rogue_crane) shape 2 at (0.052606, 4.45477, -39.75291), 64.39 m/s, step 2776 travel (0.012771, 0.001038, -0.00275) m turn 4.64 deg
   at: push_error (core/variant/variant_utility.cpp:1023)
       [0] verify (res://src/movement/solid_watch.gd:35)
       [1] _integrate_forces (res://src/movement/rigid_ball.gd:187)
SCRIPT ERROR: Assertion failed.
          at: _integrate_forces (res://src/movement/rigid_ball.gd:187)
              [0] _integrate_forces (res://src/movement/rigid_ball.gd:187)
control GREEN attack_budget exit 0, script errors 0, 326 s: attack_budget_test: PASS (24 checks)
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
control GREEN landing_shockwave:1 exit 0, script errors 0, 61 s: landing_shockwave_test: PASS
control GREEN landing_shockwave:2 exit 0, script errors 0, 54 s: landing_shockwave_test: PASS
control RED lone_attack exit 1, script errors 1, 0 s: 
SCRIPT ERROR: Parse Error: Cannot find member "YARD_TABLE" in base "res://src/game.gd".
          at: GDScript::reload (res://tests/lone_attack_test.gd:54)
ERROR: Failed to load script "res://tests/lone_attack_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
control RED ram_survivor exit 1, script errors 2, 1 s: 
SCRIPT ERROR: Parse Error: Static function "light()" not found in base "res://src/movement/grip.gd".
          at: GDScript::reload (res://tests/ram_survivor_test.gd:234)
SCRIPT ERROR: Parse Error: Static function "light()" not found in base "res://src/movement/grip.gd".
          at: GDScript::reload (res://tests/ram_survivor_test.gd:237)
ERROR: Failed to load script "res://tests/ram_survivor_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
control RED slow_gap exit 1, script errors 0, 3 s: slow_gap_test: FAIL (1 of 24 checks)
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
mine GREEN landing_shockwave:1 exit 0, script errors 0, 58 s: landing_shockwave_test: PASS
mine GREEN landing_shockwave:2 exit 0, script errors 0, 60 s: landing_shockwave_test: PASS
mine GREEN ram_survivor exit 0, script errors 0, 128 s: ram_survivor_test: PASS (49 checks)
mine GREEN slow_gap exit 0, script errors 0, 1 s: slow_gap_test: PASS (24 checks)
