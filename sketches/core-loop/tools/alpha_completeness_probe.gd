extends SceneTree

const SpatialProbe := preload("res://tools/alpha_gate/spatial_probe.gd")
const BehavioralProbe := preload("res://tools/alpha_gate/behavioral_probe.gd")
const MossProbe := preload("res://tools/alpha_gate/moss_probe.gd")

# The caller reads these lines to see that a slow machine still moves.
const CLOCK_LINE_S := 1.0
const OVER_LIMIT := 3

var _game_s := 0.0
var _next_line_s := 0.0
var _limit_s := INF


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var opts := _parse_args()
	var only := String(opts["only"])
	var plant := String(opts["plant"])
	var out_path := String(opts["out"])
	var started_ms := Time.get_ticks_msec()
	_limit_s = float(opts["limit"])

	var payload := {
		"schema": 1,
		"profile": "default",
		"only": only,
		"plant": plant,
		"sections": {},
	}

	if only == "" or only == "spatial":
		payload["sections"]["spatial"] = await SpatialProbe.run(self, plant)
	if only == "" or only == "behavioral":
		payload["sections"]["behavioral"] = await BehavioralProbe.run(self, plant, String(opts["part"]))
	if only == "" or only == "moss":
		payload["sections"]["moss"] = await MossProbe.run(self, plant)

	payload["game_s"] = snappedf(_game_s, 0.1)
	payload["elapsed_ms"] = Time.get_ticks_msec() - started_ms

	var json_text := JSON.stringify(payload, "  ")
	if out_path != "":
		var dir := out_path.get_base_dir()
		if dir != "":
			DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f == null:
			push_error("alpha_completeness_probe: cannot open %s" % out_path)
			quit(2)
			return
		f.store_string(json_text)
		f.close()
		print("alpha_completeness_probe: wrote %s (only=%s, plant=%s, ms=%d)" % [out_path, only, plant, int(payload["elapsed_ms"])])
	else:
		print(json_text)

	quit(0)


# Game time, not clock time: the same run counts the same on every machine.
func _physics_process(delta: float) -> bool:
	_game_s += delta
	if _game_s >= _next_line_s:
		_next_line_s += CLOCK_LINE_S
		print("alpha_completeness_probe: game clock %.0f s" % _game_s)
	if _game_s > _limit_s:
		push_error("alpha_completeness_probe: over the limit of %.0f game seconds" % _limit_s)
		_limit_s = INF
		quit(OVER_LIMIT)
	return false


func _parse_args() -> Dictionary:
	var opts := {"only": "", "part": "", "plant": "", "out": "", "limit": INF}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			opts["only"] = arg.trim_prefix("--only=")
		elif arg.begins_with("--part="):
			opts["part"] = arg.trim_prefix("--part=")
		elif arg.begins_with("--plant="):
			opts["plant"] = arg.trim_prefix("--plant=")
		elif arg.begins_with("--out="):
			opts["out"] = arg.trim_prefix("--out=")
		elif arg.begins_with("--limit="):
			opts["limit"] = arg.trim_prefix("--limit=").to_float()
	return opts
