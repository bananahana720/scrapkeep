extends SceneTree

# Can a ball stay by the thing you hit, and does a fast ball reach it? No keys are held in the first part.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/stay_rest_probe.gd -- --stage=6 [--at=200,154]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const REST_S := 8.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := 6
	var spot := Vector2.INF
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		elif arg.begins_with("--at="):
			var parts := arg.trim_prefix("--at=").split_floats(",")
			spot = Vector2(parts[0], parts[1])
	Engine.physics_ticks_per_second = 90
	var g := Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	g.ctx.calm = true
	for i in 90:
		await physics_frame
	var row: Dictionary = g.ctx.terrain.map().park.stay_rows[0]
	if spot == Vector2.INF:
		spot = Vector2(row.hit.at[0], row.hit.at[1])
	var reach := float(row.hit.reach_m)
	var hill: Vector2 = Vector2(g.ctx.terrain.height(spot.x + 1.0, spot.y) - g.ctx.terrain.height(spot.x - 1.0, spot.y),
		g.ctx.terrain.height(spot.x, spot.y + 1.0) - g.ctx.terrain.height(spot.x, spot.y - 1.0)) * 0.5
	print("stage %d spot %s height %.2f slope %.1f deg" % [stage, spot, g.ctx.terrain.height(spot.x, spot.y), rad_to_deg(atan(hill.length()))])
	var level: float = g.ctx.terrain.height(spot.x, spot.y)
	for way in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var far := 0.0
		while far < 120.0 and absf(g.ctx.terrain.height(spot.x + way.x * (far + 1.0), spot.y + way.y * (far + 1.0)) - g.ctx.terrain.height(spot.x + way.x * far, spot.y + way.y * far)) < 3.0:
			far += 1.0
		print("ground towards %s: %s" % [way, "no edge in 120 m" if far >= 120.0 else "edge at %.0f, %.0f" % [spot.x + way.x * far, spot.y + way.y * far]])
	for group in row.company:
		print("step %d %s from %s: ground %.1f m against %.1f m at the thing" % [group.from_step, group.kind, group.from, g.ctx.terrain.height(group.from[0], group.from[1]), level])
	for start in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		g.player.reset_to(g.ctx.terrain.drop_point(spot.x + start.x, spot.y + start.y, 1.3), Vector3.ZERO)
		var left := -1.0
		for i in int(REST_S * 90):
			await physics_frame
			var at: Vector3 = g.player.shown_position()
			if left < 0.0 and Vector2(at.x, at.z).distance_to(spot) > reach:
				left = i / 90.0
		var end: Vector3 = g.player.shown_position()
		print("rest from %s: left reach after %s, ends %.1f m away at %.2f m/s" % [start, "never" if left < 0.0 else "%.2f s" % left,
			Vector2(end.x, end.z).distance_to(spot), g.player.state.velocity.length()])
	for heading in 8:
		var dir := Vector2.from_angle(heading * TAU / 8.0)
		# Never from past a rim: the run in starts on the ground that hangs together with the thing.
		var out := 0.0
		while out < 25.0 and absf(g.ctx.terrain.height(spot.x - dir.x * (out + 1.0), spot.y - dir.y * (out + 1.0)) - g.ctx.terrain.height(spot.x - dir.x * out, spot.y - dir.y * out)) < 3.0:
			out += 1.0
		out = maxf(out - 3.0, 0.0) if out < 25.0 else out
		var from := spot - dir * out
		var speed: float = g.player.tuning.tier_cruise()
		g.player.reset_to(g.ctx.terrain.drop_point(from.x, from.y, 1.3), Vector3(dir.x, 0, dir.y) * speed)
		var best := INF
		var fast := 0.0
		for i in 270:
			await physics_frame
			var at: Vector3 = g.player.shown_position()
			var d := Vector2(at.x, at.z).distance_to(spot)
			if d < best:
				best = d
				fast = g.player.state.velocity.length()
		print("roll in from %3d deg at %.0f m/s, %.0f m out, no keys: nearest %.1f m at %.1f m/s" % [heading * 45, speed, out, best, fast])
	g.free()
	quit(0)
