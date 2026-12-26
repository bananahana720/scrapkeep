# smoke: fixed-fps=15 (six 90 Hz physics ticks per frame, every contact compared)
extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Probe := preload("res://tools/qa/snag_probe.gd")

# The planted control for tools/qa/snag_sweep.gd (map standard 8c). A fixture floor high over the
# map carries a 0.3 m lip box. The probe must report a snag at the lip, none on the same lanes once
# the lip is gone, none along a flat wall (a graze slides off), and none for the lip when the loss
# tolerance is set too loose to see it. Without the control a zero from the sweep means nothing.
# The same lip on a moving body is classed moving, on an actor (it takes damage) is no snag, and a
# low piece held 10 m over the floor gets no ride lanes (the Slag Bowl's crossbars, wave 37), one
# held 1.8 m over it, lower than the ball is tall, keeps them.
#
# Evidence limit: one fixture on a flat floor, calm world, not a run.

const FLOOR_Y := 500.0
const FLOOR_AT := Vector3(0.0, FLOOR_Y, 0.0)
const FLOOR_SIZE := Vector3(120.0, 1.0, 120.0)
const LIP_SIZE := Vector3(12.0, 0.3, 1.2)
const WALL_SIZE := Vector3(20.0, 6.0, 1.0)
const WALL_AT := Vector3(0.0, 3.5, 40.0)

var t := T.new("snag_sweep_test")


func _initialize() -> void:
	_run.call_deferred()


func _box(parent: Node, name: String, size: Vector3, at: Vector3, body: PhysicsBody3D = null) -> PhysicsBody3D:
	if body == null:
		body = StaticBody3D.new()
	body.name = name
	body.collision_layer = 1
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	body.add_child(mesh)
	parent.add_child(body)
	return body


func _snags(probe, piece: Dictionary, lanes: Array) -> Array:
	var rows := []
	for lane in lanes:
		var row: Dictionary = await probe.roll(piece, lane)
		rows.append(row)
	return rows


func _control_piece(lane: Dictionary, bounds: AABB) -> Dictionary:
	return {"path": "control", "aabb": AABB(Vector3(lane.from.x, bounds.end.y - 1.0, lane.from.y), Vector3(0, 1, 0)), "yaw": 0.0}


func _count(rows: Array) -> int:
	var n := 0
	for r in rows:
		if r.has("piece"):
			n += 1
	return n


func _skipped(rows: Array) -> int:
	var n := 0
	for r in rows:
		if r.has("skipped"):
			n += 1
	return n


func _row(hit: String, at: Array, cls: String, before := 13.0, after := 3.0, piece := "/r/Stage2/ParkRows/P/Collider") -> Dictionary:
	return {"hit": hit, "at": at, "class": cls, "speed_before": before, "speed_after": after, "visible": false, "piece": piece}


# Class and place joining on rows made by hand, each with a case that must come out the other way.
func _check_classes_and_places() -> void:
	var piece := "/root/a/Stage2/ParkRows/Park_x/Collider"
	t.eq("class: the piece's own collider", Probe.classify(piece, piece), "piece")
	t.eq("class: a part of the piece", Probe.classify("/root/a/Stage2/ParkRows/Park_x", piece), "piece")
	t.eq("class: a sibling collider of one prop", Probe.classify(piece, "/root/a/Stage2/ParkRows/Park_x/Rail"), "piece")
	t.eq("class: terrain tile", Probe.classify(piece, "/root/a/Stage2/Ground/Tiles/Tile6_7"), "ground")
	t.eq("class: the bowl floor", Probe.classify(piece, "/root/a/SlagBowl/Bowl"), "ground")
	t.eq("class: another prop's collider", Probe.classify(piece, "/root/a/Stage2/ParkRows/Park_y/Collider"), "other")
	t.eq("class: a prop under the same holder is not this piece", Probe.classify("/root/a/Stage2/ParkRows/Collider", "/root/a/Stage2/ParkRows/Other"), "other")
	t.eq("class: another shape of the piece's own body", Probe.classify("/root/a/SlagBowl/Bowl#4", "/root/a/SlagBowl/Bowl#9"), "other")
	t.eq("class: the floor trimesh of the piece's own body", Probe.classify("/root/a/SlagBowl/Bowl#4", "/root/a/SlagBowl/Bowl#0", true), "ground")
	t.eq("class: the piece's own shape", Probe.classify("/root/a/SlagBowl/Bowl#4", "/root/a/SlagBowl/Bowl#4"), "piece")
	var rows := [
		_row("/c/A", [0.0, 0.0, 0.0], "piece", 13.0, 5.0),
		_row("/c/A", [1.5, 0.0, 0.0], "piece", 13.0, 2.0),
		_row("/c/A", [3.4, 0.0, 0.0], "piece", 13.0, 6.0),
		_row("/c/A", [30.0, 0.0, 0.0], "piece"),
		_row("/c/B", [0.5, 0.0, 0.0], "ground"),
		_row("/c/A", [0.5, 0.0, 0.0], "other"),
	]
	rows[1]["visible"] = true
	var places := Probe.dedupe(rows)
	t.eq("places: 6 snags join to 4 places", places.size(), 4)
	var chain: Dictionary = {}
	for p in places:
		if p.hit == "/c/A" and p["class"] == "piece" and p.count == 3:
			chain = p
	t.check("places: snags 1.5 m and 1.9 m apart chain into one row with count, worst loss and drawn", not chain.is_empty() and chain.worst_loss == 0.85 and chain.drawn, str(places))
	t.check("places: the worst place is listed first", places[0].worst_loss >= places[places.size() - 1].worst_loss)
	# Rideable slope filter for open-ground control lanes: a 0.3 m seam step over 2 m (8.5 deg) stays in,
	# while a 60 deg canyon cliff is skipped.
	var seam_step := func(x: float, _z: float) -> float: return 0.3 if x >= 20.0 else 0.0
	var steep_cliff := func(x: float, _z: float) -> float: return maxf(0.0, (x - 20.0) * 1.732)
	var seam_deg := Probe.max_ground_slope_deg(seam_step, Vector2.ZERO, Vector2(1, 0), Probe.CONTROL_LEN)
	var cliff_deg := Probe.max_ground_slope_deg(steep_cliff, Vector2.ZERO, Vector2(1, 0), Probe.CONTROL_LEN)
	t.check("control slope filter: a 0.3 m terrain step stays rideable", seam_deg <= Probe.CONTROL_MAX_SLOPE_DEG, "%.1f deg" % seam_deg)
	t.check("control slope filter: a 60 deg cliff is skipped", cliff_deg > Probe.CONTROL_MAX_SLOPE_DEG, "%.1f deg" % cliff_deg)


# An edge that costs only a little: 0.12 m high, met 40 degrees off the square.
func _check_mild(probe, fixture: Node3D, lip: Node3D) -> void:
	lip.position.y -= 50.0
	var mild := _box(fixture, "MildLip", Vector3(12.0, 0.12, 1.2), FLOOR_AT + Vector3(0, 0.06, 0))
	await physics_frame
	await physics_frame
	var way := Vector2(0.0, -1.0).rotated(deg_to_rad(40.0))
	var row: Dictionary = await probe.roll({"path": String(mild.get_path()), "aabb": AABB(Vector3(-6.0, FLOOR_Y, -0.6), Vector3(12.0, 0.12, 1.2)), "yaw": 0.0},
		{"kind": "ride", "from": way * -12.0, "dir": way, "length_m": 24.0})
	t.check("an edge that costs 10 to 20 % of the speed is found", row.has("piece") and Probe.loss_of(row) >= 0.1 and Probe.loss_of(row) <= 0.2, str(row))
	mild.free()
	lip.position.y += 50.0


# A plate as low as the rule allows, first with an upright edge, then with a flat run-out before and behind it, then a ramp.
func _check_throws(probe, fixture: Node3D, lip: Node3D) -> void:
	lip.position.y -= 50.0
	for case: Array in [["upright edge of 0.10 m", 0.10, 0.0, true], ["upright edge of 0.06 m", 0.06, 0.0, true],
			["edge of 0.10 m with its corner cut off at 45 degrees", 0.10, 0.10, true], ["edge of 0.10 m with a flat run-out that ends level with the floor", 0.10, 1.6, true],
			["the same run-out, its foot 4 cm under the floor", 0.10, 1.6, false, 0.04],
			["ramp of 11 degrees, 5 m long", 1.0, 5.0, false]]:
		var plate := _plate(fixture, float(case[1]), float(case[2]), float(case[4]) if case.size() > 4 else 0.0)
		await physics_frame
		await physics_frame
		var piece := {}
		for p in probe.pieces(fixture):
			if String(p.path).get_file() == "Plate":
				piece = p
		var thrown := 0
		var up := 0.0
		for lane in probe.lanes(piece):
			if absf(lane.dir.x) > 0.5:
				continue
			var row: Dictionary = await probe.roll_fast(piece, lane)
			if row.has("piece"):
				thrown += 1
				up = maxf(up, float(row.up))
		t.check("a ball of 26 m/s, %s: %s" % [case[0], "thrown up" if case[3] else "not thrown"], (thrown > 0) == bool(case[3]), "%d lanes, %.1f m/s up" % [thrown, up])
		plate.free()
	lip.position.y += 50.0
	await physics_frame
	await physics_frame


# Three pieces of ground in a row, the middle one with a hole at its last corner. A hole has no height, and the box of
# all the ground must still reach over all three, or every piece beside it counts as off the map and is left out.
func _check_ground_with_a_hole(probe) -> void:
	var root_node := Node3D.new()
	var tiles := Node3D.new()
	tiles.name = "Tiles"
	root_node.add_child(tiles)
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	tiles.add_child(body)
	for k in 3:
		var heights := PackedFloat32Array()
		heights.resize(25)
		heights.fill(float(k))
		if k == 1:
			heights[24] = NAN
		var ground := HeightMapShape3D.new()
		ground.map_width = 5
		ground.map_depth = 5
		ground.map_data = heights
		var holder := CollisionShape3D.new()
		holder.shape = ground
		holder.position = Vector3(100.0 * k, 0.0, 0.0)
		body.add_child(holder)
	root.add_child(root_node)
	var box: AABB = probe.ground_bounds(root_node)
	t.check("a hole in the ground does not take the ground beside it off the map",
		box.is_finite() and box.position.is_equal_approx(Vector3(-2.0, 0.0, -2.0)) and box.end.is_equal_approx(Vector3(202.0, 2.0, 2.0)), str(box))
	root_node.free()


# A landmark 344 m high was left out as "off the map" by its middle, though its foot stands on the ground.
func _check_tall_landmark() -> void:
	var bounds := AABB(Vector3(-800.0, 0.0, -800.0), Vector3(1600.0, 136.0, 1600.0))
	var spire := {"aabb": AABB(Vector3(-25.0, 126.0, 445.0), Vector3(50.0, 344.0, 50.0)), "yaw": 0.0}
	var cloud := {"aabb": AABB(Vector3(-25.0, 400.0, 445.0), Vector3(50.0, 20.0, 50.0)), "yaw": 0.0}
	t.check("a spire whose foot stands on the map is swept", Probe.inside(spire, bounds))
	t.check("a piece far above the map is not", not Probe.inside(cloud, bounds))


# A slab 12 m wide that rises from 0.1 to 2.6 m across its width. As a whole it is taller than a ball rides, but where it
# begins it is low.
func _check_tilted(probe, fixture: Node3D, lip: Node3D, wall: Dictionary) -> void:
	lip.position.y -= 50.0
	var slab := _hull(fixture, "Tilted", [Vector3(-6, 0, -3), Vector3(-6, 0, 3), Vector3(6, 0, -3), Vector3(6, 0, 3),
		Vector3(-6, 0.1, -3), Vector3(-6, 0.1, 3), Vector3(6, 2.6, -3), Vector3(6, 2.6, 3)])
	await physics_frame
	await physics_frame
	var piece := {}
	for p in probe.pieces(fixture):
		if String(p.path).get_file() == "Tilted":
			piece = p
	var across: Array = probe.low_lanes(piece).filter(func(lane): return absf(lane.dir.y) > 0.5)
	t.check("a tilted slab is tall as a whole and low where it begins", not Probe.is_low(piece) and across.size() == 2
		and across.all(func(lane): return lane.from.x < FLOOR_AT.x), str(across))
	var thrown := 0
	for lane in across:
		thrown += int((await probe.roll_fast(piece, lane)).has("piece"))
	t.check("a ball of 26 m/s is thrown up at the slab's low part", thrown == 2, "%d of 2 lanes" % thrown)
	t.check("a wall that is tall from end to end has no low lane", probe.low_lanes(wall).is_empty() and not probe.fast_lanes(wall).is_empty())
	slab.free()
	lip.position.y += 50.0
	await physics_frame
	await physics_frame


# A plate 12 m wide and 6 m long, its two ends running out to the floor over `run_out` metres and on to `sunk` under it.
func _plate(parent: Node, height: float, run_out: float, sunk: float) -> StaticBody3D:
	var points: Array[Vector3] = []
	for x: float in [-6.0, 6.0]:
		for end: float in [-1.0, 1.0]:
			points.append(Vector3(x, height, end * 3.0))
			points.append(Vector3(x, -sunk, end * (3.0 + run_out * (height + sunk) / height)))
	return _hull(parent, "Plate", points)


func _hull(parent: Node, name: String, points: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.position = FLOOR_AT
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array(points)
	var shape := CollisionShape3D.new()
	shape.shape = hull
	body.add_child(shape)
	parent.add_child(body)
	return body


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.hud.process_mode = Node.PROCESS_MODE_DISABLED
	game.presentation.audio.engine.bot_skip_samples = true
	var source := Intent.Scripted.new()
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 1200 and not (terrain.rows_ready(1) and terrain.is_ready(1) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	await physics_frame
	for i in 30:
		await physics_frame
	var fixture := Node3D.new()
	fixture.name = "SnagFixture"
	game.add_child(fixture)
	_box(fixture, "Floor", FLOOR_SIZE, FLOOR_AT + Vector3(0, -0.5, 0))
	var lip := _box(fixture, "Lip", LIP_SIZE, FLOOR_AT + Vector3(0, LIP_SIZE.y * 0.5, 0))
	_box(fixture, "Wall", WALL_SIZE, FLOOR_AT + WALL_AT)
	await physics_frame
	await physics_frame
	var probe = Probe.new(self, game, source)
	probe.index_drawn([fixture])
	_check_ground_with_a_hole(probe)
	var found := {}
	for p in probe.pieces(fixture):
		found[String(p.path).get_file()] = p
	t.check("the lip and the wall are large pieces, the floor is one too", found.has("Lip") and found.has("Wall") and found.has("Floor"), str(found.keys()))
	var lip_lanes: Array = probe.lanes(found["Lip"])
	var wall_lanes: Array = probe.lanes(found["Wall"])
	t.check("a low piece is ridden, a tall one grazed", lip_lanes[0].kind == "ride" and wall_lanes[0].kind == "graze")

	var with_lip: Array = await _snags(probe, found["Lip"], lip_lanes)
	t.check("planted lip: at least one snag", _count(with_lip) >= 1, "%d of %d lanes, %d skipped" % [_count(with_lip), with_lip.size(), _skipped(with_lip)])
	for r in with_lip:
		if r.has("piece"):
			print("snag at ", r.at, " hit ", r.hit, " n ", r.n, " speed ", r.speed_before, " -> ", r.speed_after, " drawn ", r.visible)
			t.check("the snag is at the lip, on the lip's collider, and is drawn", absf(r.at[2] - FLOOR_AT.z) < 3.0 and String(r.hit).ends_with("Lip") and r.visible, str(r))
			break

	# The loose-tolerance case is only a control if the probe saw the lip: a blind probe also finds
	# nothing at loss 0.99, so the lip's contacts are counted and must be there.
	probe.loss = 0.99
	probe.contacts_seen = 0
	var loose: Array = await _snags(probe, found["Lip"], lip_lanes)
	t.eq("loss tolerance set too loose: the lip is missed", _count(loose), 0)
	t.check("loss tolerance set too loose: the probe still saw the lip's contacts", probe.contacts_seen > 0, "%d contacts" % probe.contacts_seen)
	probe.loss = 1.0 - Probe.KEEPS

	var lipped := {}
	for r in with_lip:
		if r.has("piece"):
			lipped = r
			break
	t.eq("the probe asks for the project's rule: 95 % of the speed is kept", Probe.new(self, game, source).loss, 1.0 - 0.95)
	t.check("a climb while rolling is no loss, a hop is, and a fall gives nothing", Probe.kept_speed(8.0, 6.0, 1.0, 10.0, true) > 10.0
		and Probe.kept_speed(8.0, 6.0, 1.0, 10.0, false) == 8.0 and Probe.kept_speed(8.0, -6.0, -1.0, 10.0, true) == 8.0)
	t.check("an edge of 0.06 m lies flush, one of 0.12 m does not", Probe.edge_m(Vector3(0.0, 0.94, -0.341)) <= Probe.FLUSH_M and Probe.edge_m(Vector3(0.0, 0.88, -0.475)) > Probe.FLUSH_M)
	t.eq("the lip's snag is classed by what it hit: the piece itself", lipped.get("class", ""), "piece")
	t.check("a loss is read from the snag's speeds", Probe.loss_of(lipped) >= 1.0 - Probe.KEEPS and Probe.loss_of(lipped) < 1.0, str(Probe.loss_of(lipped)))
	_check_classes_and_places()
	_check_tall_landmark()

	var wall: Array = await _snags(probe, found["Wall"], wall_lanes)
	t.check("flat wall grazed: no snag", _count(wall) == 0 and _skipped(wall) < wall.size(), "%d snags, %d of %d lanes skipped" % [_count(wall), _skipped(wall), wall.size()])

	await _check_mild(probe, fixture, lip)
	await _check_throws(probe, fixture, lip)
	await _check_tilted(probe, fixture, lip, found["Wall"])

	var again: Array = await _snags(probe, found["Lip"], lip_lanes)
	t.check("two runs of the same lanes give identical rows", JSON.stringify(again) == JSON.stringify(with_lip) and _count(again) >= 1)

	lip.queue_free()
	await physics_frame
	await physics_frame
	var without: Array = await _snags(probe, found["Lip"], lip_lanes)
	t.check("same lanes, lip removed: no snag", _count(without) == 0 and _skipped(without) == 0, "%d snags, %d skipped" % [_count(without), _skipped(without)])

	# The same lip on a moving body (a lift's plate) is listed as moving, not as a catch: its phase test judges it.
	var moving := _box(fixture, "MovingLip", LIP_SIZE, FLOOR_AT + Vector3(0, LIP_SIZE.y * 0.5, 0), AnimatableBody3D.new())
	await physics_frame
	await physics_frame
	var on_moving: Array = await _snags(probe, found["Lip"], lip_lanes)
	var classes := {}
	for r in on_moving:
		if r.has("piece"):
			classes[r["class"]] = true
	t.check("a lip on a moving body: a snag, classed moving and nothing else", _count(on_moving) >= 1 and classes.keys() == [Probe.MOVING], "%d snags, classes %s" % [_count(on_moving), classes.keys()])
	moving.queue_free()

	# A post the ball only clips with its side is as tall as it is, though the lane runs past it.
	for height: float in [6.0, 1.4]:
		var lane: Dictionary = lip_lanes[0]
		var aside: Vector2 = Vector2(lane.dir.y, -lane.dir.x).normalized() * 0.9
		var foot: Vector2 = lane.from + Vector2(lane.dir).normalized() * 7.0 + aside
		var post := _box(fixture, "Post", Vector3(0.6, height, 0.6), Vector3(foot.x, FLOOR_AT.y + height * 0.5, foot.y))
		await physics_frame
		await physics_frame
		var clipped: Dictionary = await probe.roll(found["Lip"], lane)
		t.check("a post of %.1f m clipped by the ball's side: %s" % [height, "tall" if height > 2.0 else "low"],
			clipped.has("piece") and bool(clipped.tall) == (height > 2.0), str(clipped))
		post.free()

	# The same lip on an actor (anything that takes damage: an enemy, a boss piece) is not the map.
	var script := GDScript.new()
	script.source_code = "extends StaticBody3D\nfunc take_damage(_amount, _source = null):\n\tpass\n"
	script.reload()
	var actor_body := StaticBody3D.new()
	actor_body.set_script(script)
	var actor := _box(fixture, "ActorLip", LIP_SIZE, FLOOR_AT + Vector3(0, LIP_SIZE.y * 0.5, 0), actor_body)
	await physics_frame
	await physics_frame
	probe.actors_seen = 0
	var on_actor: Array = await _snags(probe, found["Lip"], lip_lanes)
	t.eq("a lip that takes damage is an actor: no snag", _count(on_actor), 0)
	t.check("the actor lip's facing contacts were met and left out", probe.actors_seen > 0, "%d contacts" % probe.actors_seen)
	actor.queue_free()

	# A low piece held up over the floor (a crossbar on a mast) gets no ride lanes: they would roll under it.
	var crossbar := _box(fixture, "Crossbar", LIP_SIZE, FLOOR_AT + Vector3(0, 10.0, -30.0))
	await physics_frame
	var bar := {}
	for p in probe.pieces(fixture):
		if String(p.path).get_file() == "Crossbar":
			bar = p
	t.check("a low piece 10 m over the floor is a piece with no lanes", not bar.is_empty() and probe.lanes(bar).is_empty(), str(bar))
	# One hung lower than the ball is tall still gets its lanes: the ball can wedge under it.
	var lowbar := _box(fixture, "LowBar", LIP_SIZE, FLOOR_AT + Vector3(0, 1.8 + LIP_SIZE.y * 0.5, 30.0))
	await physics_frame
	var low := {}
	for p in probe.pieces(fixture):
		if String(p.path).get_file() == "LowBar":
			low = p
	t.check("a low piece 1.8 m over the floor (under the ball's height) keeps its ride lanes", not low.is_empty() and probe.lanes(low).size() == 4 * Probe.LANES, str(low))
	crossbar.free()
	lowbar.free()
	fixture.get_node("Wall").free()

	# Ride-lane run-out: catches an exit-edge lip and a 2 m exit blocker, but does not blame a slab
	# for a tall building standing 9 m clear across open ground.
	var slab_body := _box(fixture, "RideSlab", Vector3(20.0, 0.06, 20.0), FLOOR_AT + Vector3(0, 0.03, 0))
	await physics_frame
	await physics_frame
	var slab := {}
	for p in probe.pieces(fixture):
		if String(p.path).get_file() == "RideSlab":
			slab = p
	var exit_lane := {}
	for l in probe.lanes(slab):
		if l.dir.y > 0.99 and absf(l.from.x) < 0.1:
			exit_lane = l
			break
	t.check("ride slab has a centre +z ride lane", not exit_lane.is_empty(), str(slab))
	var slab_clean: Dictionary = await probe.roll(slab, exit_lane)
	t.check("clean ride slab: no snag", not slab_clean.has("piece") and not slab_clean.has("skipped"), str(slab_clean))
	var exit_lip := _box(fixture, "ExitLip", LIP_SIZE, FLOOR_AT + Vector3(0, 0.06 + LIP_SIZE.y * 0.5, 10.0))
	await physics_frame
	await physics_frame
	var slab_exit_lip: Dictionary = await probe.roll(slab, exit_lane)
	t.check("ride run-out catches a planted 0.3 m exit-edge lip", slab_exit_lip.has("piece") and slab_exit_lip.lane == "ride" and slab_exit_lip.hit.ends_with("/ExitLip") and Probe.loss_of(slab_exit_lip) >= 1.0 - Probe.KEEPS, str(slab_exit_lip))
	exit_lip.free()
	var close_wall := _box(fixture, "CloseWall", Vector3(12.0, 10.0, 12.0), FLOOR_AT + Vector3(0, 5.0, 18.0))
	await physics_frame
	await physics_frame
	var slab_close_wall: Dictionary = await probe.roll(slab, exit_lane)
	t.check("ride run-out catches a wall 2 m past the exit edge", slab_close_wall.has("piece") and slab_close_wall.lane == "ride", str(slab_close_wall))
	close_wall.free()
	var clear_wall := _box(fixture, "ClearWall", Vector3(12.0, 10.0, 12.0), FLOOR_AT + Vector3(0, 5.0, 25.0))
	await physics_frame
	await physics_frame
	var slab_clear_wall: Dictionary = await probe.roll(slab, exit_lane)
	t.check("ride run-out does not blame a slab for a building 9 m clear past exit", not slab_clear_wall.has("piece") and not slab_clear_wall.has("skipped"), str(slab_clear_wall))
	clear_wall.free()
	slab_body.free()
	fixture.free()
	await physics_frame
	await physics_frame

	# Real park_dam open-ground control lanes: gentle tile-seam lanes are kept (and catch a planted
	# 0.3 m seam lip), while canyon fins and spires are not misclassified as flat tile seams.
	var gb: AABB = probe.ground_bounds(game)
	var dam_all := []
	for p in probe.pieces(game):
		if Probe.inside(p, gb):
			dam_all.append(p)
	var ctl_lanes: Array = probe.control_lanes(dam_all, gb)
	var has_cliff_fin := false
	var has_spire := false
	var seam_lane := {}
	var seam_lanes := []
	for l in ctl_lanes:
		var a: Vector2 = l.from
		var d: Vector2 = l.dir
		var b: Vector2 = a + d * float(l.length_m)
		if a.distance_to(Vector2(50.0, 450.0)) < 1.0 and d.x > 0.5:
			has_cliff_fin = true
		if a.distance_to(Vector2(-50.0, -550.0)) < 1.0 and d.y > 0.5:
			has_spire = true
		if floori((a.x + 800.0) / 160.0) != floori((b.x + 800.0) / 160.0) or floori((a.y + 800.0) / 160.0) != floori((b.y + 800.0) / 160.0):
			var slope := Probe.max_ground_slope_deg(Callable(terrain, "height"), a, d, float(l.length_m))
			seam_lanes.append([slope, l])
	# The gentlest one the game lets a ball roll to its end: off the map it takes the ball back, and nothing was looked at.
	seam_lanes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var ctl_clean := {}
	for pair: Array in seam_lanes:
		seam_lane = pair[1]
		ctl_clean = await probe.roll(_control_piece(seam_lane, gb), seam_lane)
		if not ctl_clean.has("skipped"):
			break
	t.check("park_dam control lanes keep rideable tile-seam lanes and exclude cliffs/spires",
		not ctl_lanes.is_empty() and not seam_lane.is_empty() and not has_cliff_fin and not has_spire,
		"kept=%d seam=%s cliff_fin=%s spire=%s" % [ctl_lanes.size(), str(seam_lane), has_cliff_fin, has_spire])
	if not seam_lane.is_empty():
		var ctl_piece := _control_piece(seam_lane, gb)
		t.check("gentle open-ground control lane across tile seam: no snag",
			not ctl_clean.has("piece") and not ctl_clean.has("skipped"), str(ctl_clean))
		var mid: Vector2 = seam_lane.from + seam_lane.dir * 25.0
		var entry: Vector2 = mid - seam_lane.dir * 0.6
		var base_y: float = maxf(float(terrain.height(mid.x, mid.y)), float(terrain.height(entry.x, entry.y)))
		var seam_size := Vector3(1.2, 0.5, 12.0) if seam_lane.dir.x > 0.5 else Vector3(12.0, 0.5, 1.2)
		# Embed 0.2 m below ground so the exposed step at the entry face is a full 0.3 m lip.
		var planted_seam := _box(game, "PlantedControlSeam", seam_size, Vector3(mid.x, base_y + 0.05, mid.y))
		await physics_frame
		await physics_frame
		var ctl_planted: Dictionary = await probe.roll(ctl_piece, seam_lane)
		t.check("control lane with planted seam lip: snag caught",
			ctl_planted.has("piece") and ctl_planted.lane == "control" and ctl_planted.hit.ends_with("/PlantedControlSeam") and Probe.loss_of(ctl_planted) >= 1.0 - Probe.KEEPS, str(ctl_planted))
		planted_seam.free()
		await physics_frame
		await physics_frame
		var ctl_after: Dictionary = await probe.roll(ctl_piece, seam_lane)
		t.check("control lane with planted seam lip removed: no snag",
			not ctl_after.has("piece") and not ctl_after.has("skipped"), str(ctl_after))

	game.queue_free()
	await process_frame
	quit(t.verdict())
