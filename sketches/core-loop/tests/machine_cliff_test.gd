extends SceneTree
# smoke: timeout=600s fixed-fps=90
# No machine is sent onto a face it could not stand on, and no loose part lies on one: on the Sinkhole's own rock, in a booted
# game. A moved one stays dry, out of holes, on its side of every wall and no nearer the ball than a pack may come. What flies,
# burrows, is perched or is held keeps its place. --plant-climbing takes the rule away and must go red.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Footing := preload("res://src/combat/footing.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const STANDABLE_DEG := 60.0
# How many steep points are tried, this far apart along the face.
const POINTS := 40
const SPACING_M := 2.0

var t: T
var game
var ground: Callable
var foot := Vector3.INF
var up := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _h(x: float, z: float) -> float:
	return ground.call(x, z)


func _slope(at: Vector3) -> float:
	return rad_to_deg(atan(Footing.uphill(ground, at.x, at.z).length()))


func _on_the_ground(at: Vector3, over := 0.0) -> Vector3:
	return Vector3(at.x, _h(at.x, at.z) + over, at.z)


func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 3000:
		if terrain.rows_ready(STAGE) and terrain.is_ready(STAGE) and game.flow.state_name() == "stage":
			break
		await process_frame
	ground = game.combat.ground.height
	for i in 60:
		await physics_frame


# The highest face with flat ground at its foot, in the west of the park.
func _find_cliff() -> void:
	var best := 0.0
	for ix in range(-40, 41):
		for iz in range(-40, 41):
			var at := Vector3(-80.0 + ix * 3.0, 0.0, -360.0 + iz * 3.0)
			var rise := Footing.uphill(ground, at.x, at.z)
			if rise.length() < 3.0:
				continue
			var dir := Vector3(rise.x, 0.0, rise.y).normalized()
			var low := at - dir * 8.0
			var high := at + dir * 14.0
			var climb := _h(high.x, high.z) - _h(low.x, low.z)
			if climb > best and climb < 45.0 and Footing.uphill(ground, low.x, low.z).length() < 0.45:
				best = climb
				foot = low
				up = dir


# Points too steep to stand on, side by side along the face.
func _steep_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var side := up.cross(Vector3.UP)
	for k in POINTS * 3:
		var across: float = ((k + 1) / 2) * SPACING_M * (1.0 if k % 2 else -1.0)
		for i in 60:
			var at := foot + side * across + up * (i * 0.5)
			if Footing.uphill(ground, at.x, at.z).length() > Footing.MAX_SLOPE * 1.15:
				out.append(at)
				break
		if out.size() == POINTS:
			break
	return out


func _send(kind: String, at: Vector3, perch := Vector3.INF) -> Vector3:
	var unit: Node3D = game.combat.spawn_enemy(kind, at, "", perch)
	var stands := unit.global_position
	unit.withdraw()
	return stands


func _wall_between(a: Vector3, b: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 80.0, 0.5)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.look_at_from_position((a + b) * 0.5, Vector3(b.x, (a.y + b.y) * 0.5, b.z), Vector3.UP)
	return wall


func _spawns() -> void:
	var points := _steep_points()
	t.check("the face has steep points to try", points.size() >= 10, "%d" % points.size())
	var ball: Vector3 = game.player.ball_position()
	var on_face := 0
	var kept: Array = []
	var wrong: Array = []
	var shifts: Array = []
	for point in points:
		var from := _on_the_ground(point, 1.0)
		var stands := _send("chaser", from)
		var moved := _flat_gap(stands, from)
		if moved < 0.01:
			kept.append(point.snapped(Vector3.ONE))
			continue
		shifts.append(moved)
		on_face += 1 if _slope(stands) > STANDABLE_DEG else 0
		if game.combat.ground.on_water(stands) or _h(stands.x, stands.z) < game.ctx.terrain.map().sky_below() \
				or _flat_gap(stands, ball) < minf(Footing.MIN_GAP, _flat_gap(from, ball)):
			wrong.append(stands.snapped(Vector3.ONE))
	shifts.sort()
	print("  settled %d of %d, largest shift %.1f m, kept in place: %s" % [shifts.size(), points.size(), shifts[-1] if not shifts.is_empty() else 0.0, kept])
	t.check("a machine sent for on the face appears below it", shifts.size() * 2 > points.size() and on_face == 0,
		"%d moved, %d of them still on a face, %d kept" % [shifts.size(), on_face, kept.size()])
	t.check("a moved one is dry, on the ground and no nearer the ball than a pack may come", wrong.is_empty(), "%s" % [wrong])
	var steep := _on_the_ground(points[0], 1.0)
	var lower := _send("chaser", steep)
	var wall := _wall_between(steep, lower)
	await physics_frame
	await physics_frame
	var held := _send("chaser", steep)
	t.check("no machine is moved through a wall", (held - wall.global_position).dot(-up) < 0.5, "from %s to %s, wall at %s" % [steep, held, wall.global_position])
	wall.queue_free()
	await physics_frame
	# Where each stands with the rule on is where it stands with the rule off; a Warden's own code takes it to its place.
	var alone := {}
	for row: Array in [["swarm_remnant", steep], ["winch_drone", steep], ["kite_drone", steep], ["burrower", steep], ["warden", steep],
			["dispatcher", steep, steep], ["chaser", _on_the_ground(points[0], 8.0)]]:
		var planted := Footing.test_climbs_anything
		var ruled := _send(row[0], row[1], row[2] if row.size() > 2 else Vector3.INF)
		Footing.test_climbs_anything = true
		var free := _send(row[0], row[1], row[2] if row.size() > 2 else Vector3.INF)
		Footing.test_climbs_anything = planted
		var what: String = "perched dispatcher" if row.size() > 2 else ("chaser held in the air" if row[0] == "chaser" else row[0])
		alone[what] = _flat_gap(ruled, free)
	for kind: String in alone:
		t.check("left alone: " + kind, alone[kind] < 0.05, "moved %.2f m" % alone[kind])


# The rule on ground made to measure: a face that rises 3 m a metre from x = 0 to x = 10.
func _nowhere_to_go() -> void:
	var face := func(x: float, _z: float) -> float: return clampf(x * 3.0, 0.0, 30.0)
	var at := Vector3(5.0, 16.0, 0.0)
	var none := Footing.settle(face, at, func(_spot: Vector3) -> bool: return false)
	t.check("with no place to take it, a machine keeps its own", none == at, "%s" % none)
	var far := Footing.settle(face, at, func(spot: Vector3) -> bool: return spot.x < -3.0)
	t.check("a place that is refused is passed over for one further down", far.x < -3.0 and is_equal_approx(far.y, 1.0), "%s" % far)


func _loose_part() -> void:
	var steep := _steep_points()[0]
	var holder := Node3D.new()
	root.add_child(holder)
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.position = _on_the_ground(steep, 2.0)
	var loose: Node3D = EnemyMotion.fling_parts([{"node": part, "weight": 1.0, "rolls": false}], holder, up, ground)
	var piece := loose.get_child(0) as Node3D
	var lay_on_the_face := false
	var last := piece.global_position
	for tick in int(12.0 * Engine.physics_ticks_per_second):
		await physics_frame
		if not is_instance_valid(piece):
			break
		var at := piece.global_position
		var still := at.distance_to(last) < 0.002 and at.y - _h(at.x, at.z) < 1.0
		lay_on_the_face = lay_on_the_face or (still and _slope(at) > STANDABLE_DEG)
		last = at
	t.check("%d Hz: a loose part does not lie on the face" % Engine.physics_ticks_per_second, not lay_on_the_face, "%s" % [last])
	t.check("%d Hz: and comes to rest off it" % Engine.physics_ticks_per_second, _slope(last) <= STANDABLE_DEG and last.y - _h(last.x, last.z) < 1.5,
		"last seen %s, %.0f deg, %.1f m up" % [last, _slope(last), last.y - _h(last.x, last.z)])
	holder.queue_free()


func _run() -> void:
	t = T.new("machine_cliff_test")
	Footing.test_climbs_anything = "--plant-climbing" in OS.get_cmdline_user_args()
	await _boot()
	_find_cliff()
	t.check("the Sinkhole has a face to try", foot.is_finite())
	var away := foot - up * 95.0
	game.player.reset_to(_on_the_ground(away, 1.0))
	game.player.source.hold = {"brake_held": true}
	for i in 30:
		await physics_frame
	await _spawns()
	_nowhere_to_go()
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await _loose_part()
	Engine.physics_ticks_per_second = rate
	Footing.test_climbs_anything = false
	quit(t.verdict())
