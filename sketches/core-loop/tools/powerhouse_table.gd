extends SceneTree
## Prints what each way through the Dam's powerhouse gives a driver: speed out, where the ball comes
## down and the time to the Warden.
##   godot --headless --fixed-fps 90 -s tools/powerhouse_table.gd -- [over|through|skill|lip] [--trace]
## With PH_VARIANTS set to a JSON file of {name: {row id: {field: value}}}, the lines are driven once
## per variant with those pipe rows changed, to tune a shape without restarting the game.

const Lines := preload("res://tools/support/powerhouse_lines.gd")
const Drive := preload("res://tools/support/powerhouse_drive.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	var args := OS.get_cmdline_user_args()
	var trace := args.has("--trace")
	var wanted: Array = Array(args).filter(func(a): return not a.begins_with("--"))
	var game = await Drive.boot(self)
	var lines: Dictionary = Lines.all()
	var park: Dictionary = game.ctx.terrain.map().park
	var plain: Array = park["pipe_rows"]
	var variants := {"": {}}
	if OS.get_environment("PH_VARIANTS") != "":
		variants = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PH_VARIANTS")))
	for variant: String in variants:
		var rows := plain.duplicate(true)
		for row: Dictionary in rows:
			row.merge(variants[variant].get(row["id"], {}), true)
		park["pipe_rows"] = rows
		for name: String in lines:
			if not wanted.is_empty() and not wanted.any(func(w): return name.begins_with(w)):
				continue
			var d: Dictionary = await Drive.drive(self, game, lines[name])
			print("LINE ", variant, " ", Drive.describe(name, d))
			print("LINE    lost ", name, ": ", Drive.describe_loss(d))
			if trace:
				var from_z := float(OS.get_environment("PH_TRACE_Z").to_float() if OS.has_environment("PH_TRACE_Z") else 440.0)
				for s: Array in d.trace.filter(func(s): return s[1].z > from_z and fmod(s[0] + 0.01, 0.5) < 0.17):
					print("LINE    t %4.1f at (%5.1f, %5.1f, %5.1f) %3.0f m/s heading %4.0f up %4.0f -> %d" % [s[0], s[1].x, s[1].y,
						s[1].z, s[2], rad_to_deg(atan2(s[4].x, s[4].z)), s[4].y, s[3]])
	quit(0)
