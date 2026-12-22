extends SceneTree

# Roll light (mass=0) and heavy (mass=5046.25) balls up (14 and 24 m/s) and down
# (18 m/s) the landed tailings_slump ramp on park_pit's east shaft wall across
# three lanes (z = 100, 136, 172).
const Sample := preload("res://tests/support/park_sample.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("slump_roll_probe")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	var scripted := Intent.Scripted.new()
	game.player.source = scripted
	var landed := [false]
	game.events.event_started.connect(func(id):
		if id == "tailings_slump":
			landed[0] = true)
	# The shipped row is off; this run's copy is switched on as the sample.
	Sample.switch_on(game.ctx.terrain.map_for(3).park, ["tailings_slump"])
	game.flow.press_start()
	game.flow.choose_class(1)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var park: Dictionary = game.ctx.terrain.map().park
	var row: Dictionary = park.event_rows.filter(func(r): return r.id == "tailings_slump")[0]
	var face: Dictionary = row.effect.face
	var face_x_low := float(face.at[0]) - float(face.size[2]) * 0.5
	var face_x_high := float(face.at[0]) + float(face.size[2]) * 0.5
	var z_mid := float(face.at[1])
	var lanes := [z_mid - 36.0, z_mid, z_mid + 36.0]
	game.player.set_frozen(true)
	Engine.time_scale = 10.0
	for _frame in 3000:
		await physics_frame
		if landed[0]:
			break
	if not t.check("tailings_slump landed", landed[0]):
		Engine.time_scale = 1.0
		game.free()
		quit(t.verdict())
		return
	var start_t: float = game.world.events.stage_time
	for _frame in 1000:
		await physics_frame
		if game.world.events.stage_time >= start_t + float(row.effect.fill_s) + 1.0:
			break
	Engine.time_scale = 1.0
	game.player.set_frozen(false)
	var cases := [
		["up_14", face_x_low - 10.0, -98.5, Vector2(1.0, 0.0), 14.0, face_x_high + 4.0],
		["up_24", face_x_low - 10.0, -98.5, Vector2(1.0, 0.0), 24.0, face_x_high + 4.0],
		["down_18", face_x_high + 4.0, -78.5, Vector2(-1.0, 0.0), 18.0, face_x_low - 10.0],
	]
	for tier in [["light", 0.0], ["heavy", 5046.25]]:
		var m_name: String = tier[0]
		var m_val: float = tier[1]
		game.player.mass_of = func(): return m_val
		game.player.heft_of = func(): return clampf(m_val / 5046.25, 0.0, 1.0)
		for z in lanes:
			for c in cases:
				var c_name: String = c[0]
				var sx: float = c[1]
				var sy: float = c[2]
				var dir: Vector2 = c[3]
				var spd: float = c[4]
				var tx: float = c[5]
				var climbing := c_name.begins_with("up")
				var v := Vector3(dir.x * spd, 0.0, 0.0)
				game.player.reset_to(Vector3(sx, sy, z), v)
				game.player.state.velocity = v
				scripted.hold.move = -dir
				var ok := false
				var best_x := sx
				for _step in 720:
					await physics_frame
					var pos: Vector3 = game.player.shown_position()
					if climbing:
						best_x = maxf(best_x, pos.x)
						if pos.x >= tx and pos.y >= -82.0:
							ok = true
							break
					else:
						best_x = minf(best_x, pos.x)
						if pos.x <= tx and pos.y <= -96.0:
							ok = true
							break
				var end_pos: Vector3 = game.player.shown_position()
				t.check("%s z=%.0f %s" % [m_name, z, c_name], ok, "end=(%.1f,%.1f,%.1f) best_x=%.1f" % [end_pos.x, end_pos.y, end_pos.z, best_x])
	game.free()
	quit(t.verdict())
