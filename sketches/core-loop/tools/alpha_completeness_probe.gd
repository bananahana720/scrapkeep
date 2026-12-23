extends SceneTree

const SpatialProbe := preload("res://tools/alpha_gate/spatial_probe.gd")
const BehavioralProbe := preload("res://tools/alpha_gate/behavioral_probe.gd")
const MossProbe := preload("res://tools/alpha_gate/moss_probe.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var opts := _parse_args()
	var only := String(opts["only"])
	var part := String(opts["part"])
	var plant := String(opts["plant"])
	var out_path := String(opts["out"])
	var started_ms := Time.get_ticks_msec()

	if part != "" and (only != "behavioral" or not BehavioralProbe.PARTS.has(part)):
		push_error("alpha_completeness_probe: unknown part %s of section %s" % [part, only])
		quit(2)
		return

	var payload := {
		"schema": 1,
		"profile": "default",
		"only": only,
		"part": part,
		"plant": plant,
		"sections": {},
	}

	if only == "" or only == "spatial":
		payload["sections"]["spatial"] = await SpatialProbe.run(self, plant)
	if only == "" or only == "behavioral":
		payload["sections"]["behavioral"] = await BehavioralProbe.run(self, plant, part)
	if only == "" or only == "moss":
		payload["sections"]["moss"] = await MossProbe.run(self, plant)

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
		print("alpha_completeness_probe: wrote %s (only=%s, part=%s, plant=%s, ms=%d)" % [out_path, only, part, plant, int(payload["elapsed_ms"])])
	else:
		print(json_text)

	quit(0)


func _parse_args() -> Dictionary:
	var opts := {"only": "", "part": "", "plant": "", "out": ""}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			opts["only"] = arg.trim_prefix("--only=")
		elif arg.begins_with("--part="):
			opts["part"] = arg.trim_prefix("--part=")
		elif arg.begins_with("--plant="):
			opts["plant"] = arg.trim_prefix("--plant=")
		elif arg.begins_with("--out="):
			opts["out"] = arg.trim_prefix("--out=")
	return opts
