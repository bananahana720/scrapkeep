# smoke: fixed-fps=60 timeout=900s
extends SceneTree

# The mountain that came down in the last bowl is what it looks like. Wherever it may come to stand, all round and from
# the ground to where a ball gets, what is drawn and what is solid lie at most 0.4 m apart. A ball that rolls at it from
# eight sides at 8, 16 and 26 m/s never sinks into the picture, and can always roll away again: over bare ground, where
# the rock never lifts it, with the road and its slabs round the foot, and where it came down away from the way to the
# gates, in its heap. At 60, 90 and 120 Hz.
# As wide as it is there, it stands clear of the way over the road and of the way beside which it comes down, and a ball is
# out of the room it stands in before it turns solid.
# PLANT --plant-wide -> [it stands clear of the road's way], [it stands clear of the ball's way]: it is a third wider
# PLANT --plant-shallow -> [what is drawn is solid]: it stands 6 m higher
# PLANT --plant-thin -> [what is drawn is solid], [60 Hz, bare ground, 26 m/s: no ball sinks into the picture]: the solid is two metres thinner
# PLANT --plant-sill -> [60 Hz, bare ground, 26 m/s: the rock lifts no ball]: a low sill round it that is not drawn
# PLANT --plant-held -> [60 Hz, bare ground, 26 m/s: every ball rolls away again]: the ball is held where it met the rock

const T := preload("res://tests/support/t.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const IsleRig := preload("res://src/world/park/isle_rig.gd")
const Landing := preload("res://src/world/park/isle_landing.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")

const APART_M := 0.4
const WAYS := 72
const STEP_M := 0.25
const HIGH_M := 12.0
# Beside an edge the two may change so much earlier or later.
const BESIDE := [Vector2.ZERO, Vector2(-0.02, 0.0), Vector2(0.02, 0.0), Vector2(0.0, -0.15), Vector2(0.0, 0.15)]
const SIDES := 8
const SPEEDS := [8.0, 16.0, 26.0]
const FROM_M := 15.0
const LIFT_M := 0.4
const AWAY_M := 5.0
# So far off no rock comes up under the ball.
const OFF_M := 55.0
# So long after the last blow the mountain goes with the ball no more.
const SETTLED_S := 3.2
# Where the ball is until then, with its pilot looking to the gates or away from them, and where it waits after that.
const TO_THE_ROAD := [Vector3(0, 0, 560), Vector3.BACK, Vector3(0, 0, 655)]
const TO_THE_HEAP := [Vector3(0, 0, 560), Vector3.FORWARD, Vector3.INF]

var t := T.new("isle_standing_rock_test")
var game
var rig
var _drawn: TriangleMesh
var _solid: TriangleMesh


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	var run := await _starts()
	if await _comes_down(TO_THE_ROAD) and t.check("it stands beside the way to the gates", rig.leads_to_gates()):
		_plant()
		_drawn = _tree(_faces_drawn())
		_solid = _tree(_faces_solid())
		_matches()
		_takes_no_room()
		await _rolls_at("bare ground")
		await _road_comes(Vector3(-60, 0, 430))
		await _rolls_at("road")
	Engine.physics_ticks_per_second = rate
	run.close()
	await _wait(0.1)
	run = await _starts()
	if await _comes_down(TO_THE_HEAP) and t.check("it stands away from the way to the gates", not rig.leads_to_gates()):
		_drawn = _tree(_faces_drawn())
		await _road_comes(rig.tip_point() + Vector3.BACK * OFF_M)
		await _rolls_at("heap")
	Engine.physics_ticks_per_second = rate
	run.close()
	quit(t.verdict())


func _starts() -> Continued:
	var run := Continued.new(self, "isle_standing_rock")
	await run.start(5)
	game = run.game
	return run


func _rolls_at(ground: String) -> void:
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _rolls(hz, ground)


# The last blow as a player gives it. Then the ball waits where the rock comes up, so that the mountain stands on bare
# ground first.
func _comes_down(row: Array) -> bool:
	await _until(func() -> bool: return _finds_rig() and is_instance_valid(game.flow.warden), 20.0)
	await _wait(1.0)
	var driver = game.flow.warden.mount_driver
	for i in 3:
		driver.gone[i] = true
	driver.hits = 2
	await _wait(4.0)
	for tries in 14:
		if driver.hits == 3:
			break
		game.run.hp = game.run.max_hp
		game.player.reset_to(game.flow.warden.global_position + Vector3(0, 0, -16), Vector3.BACK * 30.0)
		await _until(func() -> bool: return driver.hits == 3, 1.0)
	for k in roundi(SETTLED_S * Engine.physics_ticks_per_second):
		game.camera.snap(row[1], -0.2)
		game.player.reset_to(_on_ground(row[0]))
		await physics_frame
	for k in 200:
		game.player.reset_to(_on_ground(row[2] if row[2].is_finite() else rig.tip_point() + Vector3.BACK * FROM_M))
		await _wait(0.1)
		if rig.state() == rig.LANDED and rig.tip.collision_layer == Augments.WORLD_MASK:
			break
	await _until(func() -> bool: return not game.flow.sealed, 6.0)
	return t.check("the mountain stands, solid, on bare ground", rig.state() == rig.LANDED and not rig.has_road()
			and rig.tip.collision_layer == Augments.WORLD_MASK and not rig.tip in game.player.body().get_collision_exceptions())


func _finds_rig() -> bool:
	rig = get_first_node_in_group("island_rig")
	return rig != null


func _road_comes(ball: Vector3) -> void:
	rig.set_physics_process(true)
	game.player.reset_to(_on_ground(ball))
	await _until(func() -> bool: return rig.has_road(), 3.0)
	await _wait(1.0)
	t.check("the rock comes up round it", rig.has_road())


func _plant() -> void:
	# Without this the road comes up as soon as a ball rolls off its strip.
	rig.set_physics_process(false)
	if T.plant_active("--plant-shallow"):
		rig.landmark.position.y += 6.0
		rig.tip.global_transform = rig.landmark.global_transform
	var shape: CollisionShape3D = rig.tip.find_children("*", "CollisionShape3D", true, false)[0]
	if T.plant_active("--plant-thin"):
		var faces: PackedVector3Array = shape.shape.get_faces()
		for k in faces.size():
			var flat := faces[k].slide(Vector3.UP)
			faces[k] -= flat.limit_length(2.0)
		var thin := ConcavePolygonShape3D.new()
		thin.backface_collision = shape.shape.backface_collision
		thin.set_faces(faces)
		shape.shape = thin
	if T.plant_active("--plant-sill"):
		var sill := CollisionShape3D.new()
		sill.shape = CylinderShape3D.new()
		sill.shape.radius = 8.5
		sill.shape.height = 1.6
		rig.tip.add_child(sill)
		sill.global_position = _on_ground(rig.tip_point()) + Vector3.DOWN * 1.2


# Every triangle of the mountain near its foot as it is drawn close by, in the park's own place.
func _faces_drawn() -> PackedVector3Array:
	var out := PackedVector3Array()
	for view: MeshInstance3D in rig.landmark.find_children("*", "MeshInstance3D", true, false):
		if not view.is_visible_in_tree() or view.visibility_range_begin > 0.0 or view.mesh == null:
			continue
		for surface in view.mesh.get_surface_count():
			var paint := view.mesh.surface_get_material(surface)
			if paint != null and paint.resource_name == "falling_water":
				continue
			var arrays := view.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = view.global_transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var order: Variant = arrays[Mesh.ARRAY_INDEX]
			for i: int in order if order != null and not order.is_empty() else range(points.size()):
				out.append(points[i])
	return _near(out)


func _faces_solid() -> PackedVector3Array:
	var out := PackedVector3Array()
	for body: CollisionShape3D in rig.tip.find_children("*", "CollisionShape3D", true, false):
		if body.shape is ConcavePolygonShape3D:
			out.append_array(body.global_transform * (body.shape as ConcavePolygonShape3D).get_faces())
	return _near(out)


# From the tip, so that both can be asked in the rock's own measure.
func _near(faces: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var tip: Vector3 = rig.tip_point()
	for k in range(0, faces.size(), 3):
		var a := faces[k] - tip
		var b := faces[k + 1] - tip
		var c := faces[k + 2] - tip
		if minf(a.y, minf(b.y, c.y)) < 40.0 and a.slide(Vector3.UP).length() < 60.0:
			out.append_array([a, b, c])
	return out


static func _tree(faces: PackedVector3Array) -> TriangleMesh:
	var tree := TriangleMesh.new()
	tree.create_from_faces(faces)
	return tree


# How far from the axis the outermost surface lies.
static func _reach(tree: TriangleMesh, a: float, y: float) -> float:
	var way := Vector3.BACK.rotated(Vector3.UP, a)
	var hit := tree.intersect_ray(way * 100.0 + Vector3.UP * y, -way)
	return Vector2(hit.position.x, hit.position.z).length() if not hit.is_empty() else 0.0


# The ground is not level, so the rock is asked at every place where it may come to stand.
func _matches() -> void:
	var tip: Vector3 = rig.tip_point()
	var stuck: float = _floor(tip) - tip.y
	var trees := [_drawn, _solid]
	var most := [0.0, 0.0]
	var where := ["", ""]
	var uneven := 0.0
	for foot in _feet():
		for n in WAYS:
			var a := TAU * (n + 0.1) / WAYS
			var rise := _floor(foot + Vector3.BACK.rotated(Vector3.UP, a) * 6.0) - _floor(foot)
			uneven = maxf(uneven, absf(rise))
			for k in int(HIGH_M / STEP_M) + 1:
				var y := stuck + rise + k * STEP_M
				for way in 2:
					var here := _reach(trees[way], a, y)
					var gap := here - _farthest(trees[1 - way], a, y)
					if gap > most[way]:
						most[way] = gap
						where[way] = "%.2f m above the ground, %d degrees round" % [k * STEP_M, roundi(rad_to_deg(a))]
	print("the ground round the foot is up to %.2f m higher or lower" % uneven)
	for way in 2:
		t.check("what is %s" % ["drawn is solid", "solid is drawn"][way], most[way] <= APART_M, "at most %.2f m apart, %s" % [most[way], where[way]])


func _takes_no_room() -> void:
	var stuck: float = _floor(rig.tip_point()) - rig.tip_point().y
	var wide := 1.35 if T.plant_active("--plant-wide") else 1.0
	var widest := 0.0
	var shut := -INF
	for k in int(HIGH_M / STEP_M) + 1:
		var up := k * STEP_M
		for n in WAYS:
			var here := maxf(_reach(_solid, TAU * n / WAYS, stuck + up), _reach(_drawn, TAU * n / WAYS, stuck + up)) * wide
			# As high as a ball on the ground.
			if up <= Tuning.RADIUS * 2.0:
				widest = maxf(widest, here)
			shut = maxf(shut, here + Tuning.RADIUS - IsleRig.TIP_ROOM_M - (stuck + up) * IsleRig.TIP_WIDENS)
	t.check("it stands clear of the road's way", IsleRig.ASIDE_M - widest >= IsleRig.ROAD_LANE_M, "%.1f m wide to each side, %.1f m from the middle of the road" % [widest, IsleRig.ASIDE_M - widest])
	t.check("it stands clear of the ball's way", widest + Tuning.RADIUS + APART_M <= Landing.BESIDE_AT_RIM_M, "%.1f m between them" % (Landing.BESIDE_AT_RIM_M - widest - Tuning.RADIUS))
	t.check("a ball is out of its room before it turns solid", shut <= 0.0, "%.1f m to spare" % -shut)


# Beside the way to the gates, and anywhere in the bowl off what stands there.
func _feet() -> Array[Vector3]:
	var middle: Vector3 = rig.rest.origin
	var out: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		for part in 4:
			out.append(middle + Vector3(IsleRig.ASIDE_M * side, 0.0, lerpf(Landing.ROAD_FROM.x, Landing.ROAD_FROM.y, part / 3.0)))
	for ring: float in [0.3, 0.65, 1.0]:
		for k in 8:
			var at := middle + Vector3.BACK.rotated(Vector3.UP, TAU * (k + 0.5) / 8.0) * Landing.BOWL_M * ring
			if not Landing.STANDS_THERE.any(func(row: Vector3) -> bool: return Vector2(at.x - row.x, at.z - row.y).length() < row.z):
				out.append(at)
	return out


static func _farthest(tree: TriangleMesh, a: float, y: float) -> float:
	var out := 0.0
	for d: Vector2 in BESIDE:
		out = maxf(out, _reach(tree, a + d.x, y + d.y))
	return out


func _rolls(hz: int, ground: String) -> void:
	var foot := _on_ground(rig.tip_point())
	for speed: float in SPEEDS:
		var sunk := -INF
		var lifted := -INF
		var met := 0
		var stayed := ""
		var least := INF
		for n in SIDES:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * n / SIDES)
			_send_machines_away()
			game.run.hp = game.run.max_hp
			game.player.source.hold = {}
			game.player.reset_to(_on_ground(foot + out * FROM_M), -out * speed)
			var touched := false
			for tick in int(hz * (1.0 + FROM_M / speed)):
				await physics_frame
				var at: Vector3 = game.player.shown_position()
				if _off(at) > FROM_M + 1.0:
					break
				var deep := _deep(at)
				sunk = maxf(sunk, deep)
				touched = touched or deep > -0.3
				if touched:
					lifted = maxf(lifted, at.y - _floor(at) - Tuning.RADIUS)
			met += int(touched)
			# From where it is now the pilot drives off, straight away from the rock.
			var from := _off(game.player.shown_position())
			var held: Vector3 = game.player.shown_position()
			var off: Vector3 = (held - foot).slide(Vector3.UP).normalized()
			game.camera.snap(off, -0.2)
			game.player.source.hold = {"move": Vector2(0.0, 1.0)}
			var gained := 0.0
			for tick in hz * 3:
				if T.plant_active("--plant-held"):
					game.player.reset_to(held)
				await physics_frame
				sunk = maxf(sunk, _deep(game.player.shown_position()))
				gained = maxf(gained, _off(game.player.shown_position()) - from)
				if gained > AWAY_M:
					break
			least = minf(least, gained)
			if gained < AWAY_M:
				stayed += "%d " % (n * 360 / SIDES)
		game.player.source.hold = {}
		var label := "%d Hz, %s, %.0f m/s: " % [hz, ground, speed]
		t.check(label + "no ball sinks into the picture", sunk <= APART_M, "at most %.2f m, %d of %d met the rock" % [sunk, met, SIDES])
		if ground == "bare ground":
			t.check(label + "every ball meets the rock", met == SIDES, "%d" % met)
			t.check(label + "the rock lifts no ball", lifted <= LIFT_M, "%.2f m" % lifted)
		t.check(label + "every ball rolls away again", stayed == "", "%.1f m at least%s" % [least, "" if stayed == "" else ", not from " + stayed])


# How deep the ball stands in what is drawn of the rock, over its whole height.
func _deep(at: Vector3) -> float:
	var from: Vector3 = at - rig.tip_point()
	var out := Vector2(from.x, from.z).length()
	if out > 20.0:
		return -INF
	var most := -INF
	for up: float in [-0.8, -0.5, -0.2, 0.0, 0.2, 0.5, 0.8]:
		most = maxf(most, _reach(_drawn, atan2(from.x, from.z), from.y + up) - out + sqrt(1.0 - up * up) * Tuning.RADIUS)
	return most


func _off(at: Vector3) -> float:
	return (at - rig.tip_point()).slide(Vector3.UP).length()


func _floor(at: Vector3) -> float:
	return game.ctx.terrain.height(at.x, at.z)


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _floor(at) + Tuning.RADIUS + 0.02, at.z)


func _send_machines_away() -> void:
	for machine in get_nodes_in_group("enemy"):
		machine.queue_free()


func _wait(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame


func _until(done: Callable, within_s: float) -> void:
	for i in roundi(within_s * Engine.physics_ticks_per_second):
		if done.call():
			return
		await physics_frame
