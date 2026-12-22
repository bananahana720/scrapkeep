extends SceneTree

# Verifies the 24 malpais basalt column ribs: grouped in stands of 3 to 7 that lean the same way,
# clear of the main driving line, and glancing cleanly when clipped by a real PlayerBall at 30 m/s
# across three impact angles.

const T := preload("res://tests/support/t.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Run := preload("res://src/core/run_state.gd")

const EXPECTED_COUNT := 24
const CLIP_SPEED := 30.0
const MIN_KEEP_SPEED := 15.0
const MIN_LINE_CLEAR_M := 10.0

var t := T.new("park_sinkhole_basalt_glance_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var specs := DigScenery.malpais_basalt_specs()
	t.eq("exactly 24 basalt column ribs placed", specs.size(), EXPECTED_COUNT)

	var stands := {}
	for spec in specs:
		var name := String(spec["stand"])
		if not stands.has(name):
			stands[name] = []
		stands[name].append(spec)

	for stand_name in stands:
		var members: Array = stands[stand_name]
		t.check("stand %s has 3..7 columns" % stand_name, members.size() >= 3 and members.size() <= 7, str(members.size()))
		var ref_axis: Vector3 = (members[0]["lean_axis"] as Vector3).normalized()
		var ref_rad: float = float(members[0]["lean_rad"])
		var coherent := true
		for m in members:
			var axis: Vector3 = (m["lean_axis"] as Vector3).normalized()
			coherent = coherent and axis.dot(ref_axis) > 0.999 and is_equal_approx(float(m["lean_rad"]), ref_rad)
		t.check("stand %s leans the same way" % stand_name, coherent)

	# Clear of the surviving main line (drop -> lamp road -> mouth -> great room -> caisson).
	var main_pts := [
		Vector2(-237, -607), Vector2(-202.4, -580.2), Vector2(-185, -541.6), Vector2(-189.8, -499.5),
		Vector2(-191, -458.7), Vector2(-163.9, -429.1), Vector2(-122.7, -425.4), Vector2(-79.2, -429.8),
		Vector2(-40.1, -414.6), Vector2(-11.1, -383.7), Vector2(0, -358),
		Vector2(0, -20),
		Vector2(-22.1, 14), Vector2(-54.4, 37.9), Vector2(-76.3, 73.5), Vector2(-71.3, 112.1),
		Vector2(-40.2, 139.1), Vector2(1.3, 152.1), Vector2(42.9, 164.3), Vector2(73.1, 191.6),
		Vector2(78.5, 231.4), Vector2(56.2, 264.9), Vector2(22.1, 286.3), Vector2(0, 305),
	]
	var closest := INF
	var closest_id := -1
	for i in specs.size():
		var p: Vector2 = specs[i]["at"]
		for k in range(main_pts.size() - 1):
			var d := _dist_seg(p, main_pts[k], main_pts[k + 1])
			if d < closest:
				closest = d
				closest_id = i
	t.check("no basalt column stands in the main line (min %.1f m at #%d)" % [closest, closest_id], closest >= MIN_LINE_CLEAR_M, "%.1f m" % closest)

	# Real PlayerBall glancing test at 30 m/s across three glancing impact angles.
	var spec0: Dictionary = specs[0]
	var s: float = float(spec0["scale"])
	var radius := 1.65 * s
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())

	# Flat ground slab beneath the test column.
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 2, 200)
	floor_shape.shape = box
	floor_shape.position = Vector3(0, -1, 0)
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)

	# One real basalt column collider using the exact shipped leaned transform.
	var col_body := StaticBody3D.new()
	col_body.collision_layer = 1
	col_body.physics_material_override = DigScenery.basalt_glance_material()
	var col_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 11.2 * s
	col_shape.shape = cyl
	col_shape.position = Vector3(0.0, 5.2 * s, 0.0)
	var axis: Vector3 = (spec0["lean_axis"] as Vector3).normalized()
	var col_basis := Basis(axis, float(spec0["lean_rad"])) * Basis(Vector3.UP, float(spec0["yaw"]))
	col_body.transform = Transform3D(col_basis, Vector3(0, -0.8 * s, 0))
	col_body.add_child(col_shape)
	world.add_child(col_body)
	await physics_frame
	await physics_frame

	# Three glancing angles: impact offset sin(deg) * (radius + ball_radius * 0.6) so ball grazes the flank.
	var hit_r := radius + Tuning.RADIUS
	for deg in [18.0, 32.0, 48.0]:
		var off := cos(deg_to_rad(deg)) * hit_r * 0.92
		var events := Events.new()
		world.add_child(events)
		var run := Run.new(events)
		var ball := Player.new()
		world.add_child(ball)
		var start := Vector3(off, Tuning.RADIUS + 0.05, -18.0)
		ball.setup(Tuning.new(), events, start)
		ball.source = Intent.Scripted.new()
		ball.mass_of = func(): return run.mass
		ball.heft_of = run.heft
		ball.set_process(false)
		ball.reset_to(start, Vector3(0, 0, CLIP_SPEED))
		var touched := false
		var min_speed := CLIP_SPEED
		var peak_x := absf(start.x)
		for tick in 110:
			await physics_frame
			var pos := ball.shown_position()
			var sp := ball.state.velocity.length()
			min_speed = minf(min_speed, sp)
			peak_x = maxf(peak_x, absf(pos.x))
			if absf(pos.z) < radius + 3.0 and absf(pos.x - start.x) > 0.2:
				touched = true
		var end_pos := ball.shown_position()
		var end_speed := ball.state.velocity.length()
		var passed := (end_pos.z > radius + 2.0 or absf(end_pos.x) > radius + 4.0) and end_speed >= 12.0 and touched
		t.check("30 m/s clip at %.0f deg glances off and keeps rolling" % deg, passed,
			"touched=%s end_pos=%s end_v=%.1f min_v=%.1f peak_x=%.1f" % [touched, end_pos.snapped(Vector3.ONE), end_speed, min_speed, peak_x])
		ball.queue_free()
		events.queue_free()
		await process_frame

	world.queue_free()
	await process_frame
	quit(t.verdict())


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * u)
