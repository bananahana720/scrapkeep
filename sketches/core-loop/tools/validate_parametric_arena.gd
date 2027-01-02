extends SceneTree

## Headless CLI validator for ParametricArena scenes.
## Usage:
##   godot --headless --path sketches/core-loop \
##     --script res://tools/validate_parametric_arena.gd -- \
##     --scene=res://src/dev/scrapyard_ambush_arena.tscn \
##     --seeds=270927,104729,88412
## Prints a structured JSON report and exits non-zero on constraint failure.

const DEFAULT_SCENE := "res://src/dev/scrapyard_ambush_arena.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _parse_args() -> Dictionary:
	var scene_path: String = DEFAULT_SCENE
	var seeds: Array[int] = []
	var min_corridor_override: float = -1.0
	for raw_arg: String in OS.get_cmdline_user_args():
		if raw_arg.begins_with("--scene="):
			scene_path = raw_arg.trim_prefix("--scene=").strip_edges()
		elif raw_arg.begins_with("--arena-seed="):
			var one_val: String = raw_arg.trim_prefix("--arena-seed=").strip_edges()
			if one_val.is_valid_int():
				seeds.append(one_val.to_int())
		elif raw_arg.begins_with("--seeds="):
			var csv: String = raw_arg.trim_prefix("--seeds=").strip_edges()
			for part: String in csv.split(",", false):
				var tok: String = part.strip_edges()
				if tok.is_valid_int():
					seeds.append(tok.to_int())
		elif raw_arg.begins_with("--min-corridor-override="):
			var mc_str: String = raw_arg.trim_prefix("--min-corridor-override=").strip_edges()
			if mc_str.is_valid_float():
				min_corridor_override = mc_str.to_float()
		elif not raw_arg.begins_with("--") and raw_arg.ends_with(".tscn"):
			scene_path = raw_arg.strip_edges()
	return {"scene": scene_path, "seeds": seeds, "min_corridor_override": min_corridor_override}


func _run() -> void:
	var opts: Dictionary = _parse_args()
	var scene_path: String = String(opts["scene"])
	var requested_seeds: Array[int] = []
	requested_seeds.assign(opts["seeds"])
	var min_corridor_override: float = float(opts["min_corridor_override"])

	if not ResourceLoader.exists(scene_path):
		var err_doc: Dictionary = {
			"passed": false,
			"scene": scene_path,
			"violations": [{"code": "SCENE_NOT_FOUND", "detail": "Missing scene: " + scene_path}],
			"runs": [],
		}
		print(JSON.stringify(err_doc, "  "))
		quit(2)
		return

	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		var err_load: Dictionary = {
			"passed": false,
			"scene": scene_path,
			"violations": [{"code": "SCENE_LOAD_FAILED", "detail": "Could not load PackedScene: " + scene_path}],
			"runs": [],
		}
		print(JSON.stringify(err_load, "  "))
		quit(2)
		return

	var inst: Node = packed.instantiate()
	if not (inst is ParametricArena):
		if inst != null:
			inst.free()
		var err_type: Dictionary = {
			"passed": false,
			"scene": scene_path,
			"violations": [{"code": "INVALID_ROOT_TYPE", "detail": "Scene root must be a ParametricArena"}],
			"runs": [],
		}
		print(JSON.stringify(err_type, "  "))
		quit(2)
		return

	var arena: ParametricArena = inst as ParametricArena
	arena.auto_solve_on_ready = false
	if min_corridor_override > 0.0:
		arena.min_dash_corridor = min_corridor_override
	root.add_child(arena)
	await physics_frame
	await physics_frame

	var seeds_to_run: Array[int] = requested_seeds
	if seeds_to_run.is_empty():
		seeds_to_run = [arena.arena_seed]

	var runs: Array[Dictionary] = []
	var all_violations: Array[Dictionary] = []
	var all_passed: bool = true

	for s_val: int in seeds_to_run:
		arena.arena_seed = s_val
		var report: Dictionary = arena.solve()
		runs.append(report)
		var r_passed: bool = bool(report.get("passed", false))
		if not r_passed:
			all_passed = false
		var r_viols: Array = report.get("violations", [])
		for v: Variant in r_viols:
			var v_entry: Dictionary = v
			var vdict: Dictionary = v_entry.duplicate()
			vdict["arena_seed"] = s_val
			all_violations.append(vdict)

	var output: Dictionary = {
		"passed": all_passed,
		"scene": scene_path,
		"seeds_tested": seeds_to_run,
		"violations": all_violations,
		"runs": runs,
	}
	print(JSON.stringify(output, "  "))

	root.remove_child(arena)
	arena.free()
	quit(0 if all_passed else 1)
