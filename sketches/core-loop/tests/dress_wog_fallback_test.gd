extends "res://tests/dress_wog_test.gd"

class Warnings extends Logger:
	var lines: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String,
			rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		var message := code + rationale
		if error_type == Logger.ERROR_TYPE_WARNING and message.begins_with("spillway_scenery: missing or invalid prop finish"):
			lines.append(message)


const REACH_GREYBOX := 40


func _run() -> void:
	_t.suite = "dress_wog_fallback_test"
	var warning_log := Warnings.new()
	OS.add_logger(warning_log)
	var healthy: String = Scenery.prop_shader_path
	Scenery.prop_shader_path = "res://assets/materials/wog_missing.gdshader"
	await _boot()
	var physics := []
	if game.flow != null:
		for stage in [1, 2]:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
			await process_frame
			var stage_root: Node3D = game.ctx.terrain.geometry_root(stage)
			var counts := _counts(stage_root, stage)
			_t.check("missing asset keeps today's exact greybox count", counts.greybox == (12 if stage == 1 else REACH_GREYBOX) and counts.white == 0)
			_snapshot(stage_root, "Stage%d" % stage, physics)
			for view in stage_root.find_children("*", "MeshInstance3D", true, false):
				_t.check("missing asset never partly dresses props", not view.has_meta("spillway_finish"))
		game.world.contraptions[2].reset()
		_t.check("fallback survives cache reset", _counts(game.ctx.terrain.geometry_root(2), 2).greybox == REACH_GREYBOX)
	var expected = JSON.parse_string(FileAccess.get_file_as_string(PHYSICS_BASELINE))
	_t.check("fallback keeps base collision ordering and transforms", JSON.parse_string(JSON.stringify(physics)) == expected)
	_t.check("both stages and repeated cache resets emit one warning", warning_log.lines.size() == 1)
	if not warning_log.lines.is_empty():
		print("wog fallback warning: " + warning_log.lines[0])
	Scenery.prop_shader_path = healthy
	var stage_root: Node3D = game.ctx.terrain.geometry_root(2)
	Scenery.dress_props(stage_root)
	var counts := _counts(stage_root, 2)
	_t.check("healthy path recovers without rebuilding physics", counts.greybox == 0 and counts.white == 0)
	Scenery.prop_shader_path = "res://src/core/palette.gd"
	_t.check("malformed asset type returns fallback", Scenery._prop_shader() == null)
	_t.check("invalid resource also warns only once", Scenery._prop_shader() == null and warning_log.lines.size() == 2)
	Scenery.prop_shader_path = healthy
	_t.check("fallback has no engine or script errors", error_log.errors == 0)
	game.free()
	OS.remove_logger(warning_log)
	OS.remove_logger(error_log)
	quit(_t.verdict())
