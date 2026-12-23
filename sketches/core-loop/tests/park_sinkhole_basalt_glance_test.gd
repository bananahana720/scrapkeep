extends SceneTree

# Verifies the Sinkhole malpais basalt column wall stands: grouped in cohesive multi-wall stands
# that lean the same way per stand, clear of the main driving line and cavern landing zones, and
# glancing cleanly when clipped by a real PlayerBall at 30 m/s across three impact angles.

const T := preload("res://tests/support/t.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Run := preload("res://src/core/run_state.gd")

const CLIP_SPEED := 30.0
const MIN_LINE_CLEAR_M := 10.0
# The packed wall sections that still stand, and their groups. Where one makes room for single columns, both go down and
# BASALT_CLIFFS grows. At 0 the checks of the sections have nothing to look at and those of the cliffs carry on alone.
const WALL_SECTIONS := 14
const WALL_STANDS := 5

var t := T.new("park_sinkhole_basalt_glance_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var specs := DigScenery.malpais_basalt_specs()
	t.check("%d packed wall sections stand" % WALL_SECTIONS, specs.size() == WALL_SECTIONS, str(specs.size()))
	var pieces := DigScenery.BASALT_CLIFFS.map(func(row: Dictionary) -> String: return row.kind)
	for kind: String in ["basalt_cliff_a", "basalt_cliff_b", "basalt_stand_a"]:
		t.check("%s of single columns stands in the Sinkhole" % kind, kind in pieces, str(pieces))

	var stands := {}
	for spec in specs:
		var name := String(spec["stand"])
		if not stands.has(name):
			stands[name] = []
		stands[name].append(spec)

	t.check("they stand in %d groups" % WALL_STANDS, stands.size() == WALL_STANDS, str(stands.size()))
	for stand_name in stands:
		var members: Array = stands[stand_name]
		t.check("stand %s forms a packed group (2..7 wall sections)" % stand_name, members.size() >= 2 and members.size() <= 7, str(members.size()))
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
	var places: Array[Vector2] = []
	for spec: Dictionary in specs:
		places.append(spec["at"])
	for row: Dictionary in DigScenery.BASALT_CLIFFS:
		if String(row.kind).begins_with("basalt_stand"):
			places.append(row.at)
	var closest := INF
	var closest_id := -1
	var blocked_zone := ""
	for i in places.size():
		var p := places[i]
		for k in range(main_pts.size() - 1):
			var d := _dist_seg(p, main_pts[k], main_pts[k + 1])
			if d < closest:
				closest = d
				closest_id = i
		if (p.x >= -49.0 and p.x <= 49.0 and p.y >= -291.0 and p.y <= -101.0) \
				or (p.x >= -45.0 and p.x <= 45.0 and p.y >= -385.0 and p.y <= -291.0) \
				or (p.x >= -45.0 and p.x <= 62.0 and p.y >= -96.0 and p.y <= 75.0) \
				or p.distance_to(Vector2(66.0, -6.0)) < 8.0:
			blocked_zone = "#%d@%s" % [i, str(p)]
	t.check("no basalt column wall stands in the main line (min %.1f m at #%d)" % [closest, closest_id], closest >= MIN_LINE_CLEAR_M, "%.1f m" % closest)
	t.check("no basalt column wall stands in corkscrew, mouth, great-room landing or lift zone", blocked_zone.is_empty(), blocked_zone)

	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(200, 2, 200)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, -1, 0)
	floor_body.add_child(floor_shape)
	world.add_child(floor_body)

	if not specs.is_empty():
		await _clip_wall(world, specs[mini(1, specs.size() - 1)])
	await _glide_along_cliffs(world)
	world.queue_free()
	await process_frame
	quit(t.verdict())


# Real PlayerBall glancing test at 30 m/s against a shipped wall BoxShape3D collider.
func _clip_wall(world: Node3D, spec0: Dictionary) -> void:
	var bounds := DigScenery.basalt_column_collider_spec(spec0)
	var s: float = float(spec0["scale"])
	var sz: Vector3 = (bounds["size"] as Vector3) * s
	var box_sz := Vector3(maxf(1.0, sz.x - 0.3), sz.y, maxf(1.0, sz.z - 0.3))
	var half_x := box_sz.x * 0.5

	var col_body := StaticBody3D.new()
	col_body.collision_layer = 1
	col_body.physics_material_override = DigScenery.basalt_glance_material()
	var col_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = box_sz
	col_shape.shape = wall_box
	col_shape.position = (bounds["offset"] as Vector3) * s
	# Turn wall 25 degrees so the ball clips and glances along its face.
	col_body.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(25.0)), Vector3(0, -0.15, 0))
	col_body.add_child(col_shape)
	world.add_child(col_body)
	await physics_frame
	await physics_frame

	for x_off in [-half_x + 2.0, -half_x + 0.6, half_x - 1.2]:
		var events := Events.new()
		world.add_child(events)
		var run := Run.new(events)
		var ball := Player.new()
		world.add_child(ball)
		var start := Vector3(x_off, Tuning.RADIUS + 0.05, -22.0)
		ball.setup(Tuning.new(), events, start)
		ball.source = Intent.Scripted.new()
		ball.mass_of = func(): return run.mass
		ball.heft_of = run.heft
		ball.set_process(false)
		ball.reset_to(start, Vector3(0, 0, CLIP_SPEED))
		var touched := false
		for tick in 110:
			await physics_frame
			if absf(ball.shown_position().x - start.x) > 0.35:
				touched = true
		var end_speed := ball.state.velocity.length()
		var passed := end_speed >= 12.0 and touched
		t.check("30 m/s clip at x=%.1f glances off wall collider and keeps rolling" % x_off, passed,
			"touched=%s end_v=%.1f pos=%s" % [touched, end_speed, ball.shown_position().snapped(Vector3.ONE)])
		ball.queue_free()
		events.queue_free()
		await process_frame

	col_body.queue_free()
	await process_frame


# A ball that meets a cliff or a stand of single columns at 10 degrees runs along its whole length and keeps its speed.
# One that clips it at 25 degrees and 30 m/s is thrown clear of it and rolls on.
func _glide_along_cliffs(world: Node3D) -> void:
	var kinds := {}
	for row: Dictionary in DigScenery.BASALT_CLIFFS:
		kinds[[String(row.kind), float(row.scale)]] = true
	for key: Array in kinds:
		var kind: String = key[0]
		var size: float = key[1]
		var piece := DigScenery.basalt_cliff_piece(kind, size)
		var front := (piece.find_child(kind, true, false) as MeshInstance3D).mesh.get_aabb().end.z * size
		world.add_child(piece)
		await physics_frame
		await physics_frame
		for meet: Array in [[1.0, 10.0, 20.0, 16.0, 3.0], [-1.0, 10.0, 20.0, 16.0, 3.0], [1.0, 25.0, CLIP_SPEED, 12.0, 5.0], [-1.0, 25.0, CLIP_SPEED, 12.0, 5.0]]:
			var way: float = meet[0]
			var angle: float = deg_to_rad(meet[1])
			var events := Events.new()
			world.add_child(events)
			var run := Run.new(events)
			var ball := Player.new()
			world.add_child(ball)
			var heading := Vector3(way * cos(angle), 0.0, -sin(angle))
			var start := Vector3(-way * 4.0, Tuning.RADIUS + 0.05, front + 1.3) - heading * 8.0
			ball.setup(Tuning.new(), events, start)
			ball.source = Intent.Scripted.new()
			ball.mass_of = func(): return run.mass
			ball.heft_of = run.heft
			ball.set_process(false)
			ball.reset_to(start, heading * float(meet[2]))
			var least := INF
			var high := 0.0
			var nearest := INF
			for tick in 180:
				await physics_frame
				var at := ball.shown_position()
				nearest = minf(nearest, at.z)
				high = maxf(high, at.y)
				least = minf(least, ball.state.velocity.length())
				if at.x * way > 11.0:
					break
			var end := ball.shown_position()
			t.check("%s at size %.1f: %.0f m/s at %.0f degrees glides past, heading %+.0f" % [kind, size, meet[2], meet[1], way],
				end.x * way > 11.0 and nearest < front + 1.1 and least >= float(meet[3]) and high < float(meet[4]),
				"slowest %.1f m/s, highest %.1f m, nearest %.2f m before the stumps, end %s" % [least, high, nearest - front, end.snapped(Vector3.ONE * 0.1)])
			ball.queue_free()
			events.queue_free()
			await process_frame
		piece.queue_free()


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * u)
