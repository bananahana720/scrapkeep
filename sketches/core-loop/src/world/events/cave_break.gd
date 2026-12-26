extends Node3D

# What a roof that falls in looks like. The floor breaks into thick plates over dark ground. They go down with the lid,
# the middle first, and come to lie tilted on the banks. Along the edge some stay hanging with their broken face to the
# hole. A torn ledge of the old floor runs round it, and cracks run out from it. Dust and stones fly while it goes.
# Nothing here is solid: `cave_sides.gd` and the lid carry the ball. A plate or a heap that stands up out of them lies
# down flat before a ball reaches it. It is built with the park, a piece at a time, and hidden until the lid starts down.
# How far the lid is down alone says where a plate is, so a lid that waits halfway holds them all still.

const Scatter := preload("res://src/world/scatter.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Faces := preload("res://src/world/events/rock_faces.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const CaveInView := preload("res://src/world/events/cave_in_view.gd")

# The ledge ends where the bank lies this far under the old floor. So it follows the round hole and not the square one.
const LEDGE_OVER_M := Vector2(0.1, 0.3)
const LEDGE_AT_LEAST_M := 0.45
const LEDGE_THICK_M := 1.1
const LEDGE_STEP_M := 0.8
const LEDGE_UNDER_M := 0.01
# One plate for every so many metres each way, and how far its middle may stray from there.
const PLATE_M := 5.8
const STRAY := 0.36
const PLATE_THICK_M := Vector2(1.1, 1.6)
const TORN_STEP_M := 0.9
const TORN_M := 0.5
# Rock breaks in beds. By bed: how far down its foot lies, and how far in from the edge of the plate its rock stands.
const BEDS := [Vector2(0.16, 0.02), Vector2(0.24, 0.2), Vector2(0.55, 0.06), Vector2(0.66, 0.26), Vector2(1.0, 0.34)]
const BED_ROUGH_M := 0.16
const GAP_M := 0.05
# How a plate comes to lie: tilted this far beyond the ground under it, its middle this far over that ground, worn down to
# this size by the fall, and moved in from the ledge.
const TILT_DEG := Vector2(14.0, 34.0)
const LIES_OVER_M := Vector2(0.35, 1.0)
const WORN := 0.88
const SLIDES_IN_M := 0.7
# This share of the plates along the edge stays hanging there, a little lower than the old floor and leaning in.
const HANGS := 0.6
const HANGS_UNDER_M := Vector2(0.06, 0.3)
const HANGS_DEG := Vector2(2.0, 7.0)
# Heaps of small rock between the plates, by the model the park's other rubble is.
const HEAP := "glb:res://assets/models/dig_stone/rubble_cluster.glb"
const HEAPS := 16
const HEAP_PARTS := 6
const HEAP_SIZE := Vector2(0.7, 1.35)
# The dark ground under it all, over the solid by no more than the eye forgives.
const DARK_OVER_M := 0.015
const DARK_STEP_M := 1.0
# It starts where the solid is about this deep, so that its outline follows the round bank and not the square hole.
const DARK_FROM_M := 0.24
# The way of a plate is worked out in so many steps when the park is built, so that a fall only reads it.
const STEPS := 24
# The outermost plates start down when the lid is this far on its way.
const STARTS_LAST := 0.35
# A plate that lets go is down after this share of the way: it drops faster than the lid sinks.
const FALLS := 0.42
# From here on nothing falls any more: the last plates lie, and only the ground under them still sinks.
const ALL_DOWN := STARTS_LAST + FALLS
const TIPS := 1.9
# A plate lies down where the ball will be in this time, and takes this long.
const AHEAD_S := 0.22
const NEAR_M := 1.6
const LIES_DOWN_S := 0.07
const FLAT_OVER_M := 0.03
const CRACKS := 9
const CRACK_M := Vector2(5.0, 12.0)
const CRACK_WIDE_M := 0.6
const CRACK_STEP_M := 0.8
const CRACK_TURNS := 0.55
# It starts this far inside the broken edge, so that it runs out of the hole.
const CRACK_FROM_M := 0.5
const CRACK_OVER_M := 0.04
# This share of the cracks splits, this far on its way.
const CRACK_SPLITS := 0.6
const CRACK_SPLITS_AT := 0.4
# Dust rises along the broken edge, so close that the clouds join, and only a little where the plates come down. It stays
# lower and thinner than a plate that tips, or a ball on the way there would see nothing but dust.
const EDGE_CLOUDS := 44
const INNER_CLOUDS := 6
const EDGE_CLOUD_M := Vector2(3.8, 8.5)
const INNER_CLOUD_M := Vector2(3.0, 4.5)
const CLOUD_LOW := Vector2(0.38, 0.8)
const CLOUD_TALL_M := 2.6
const CLOUD_STRAYS_M := 1.4
const CLOUD_S := Vector2(1.1, 1.9)
const EDGE_ALPHA := Vector2(0.18, 0.38)
const INNER_ALPHA := 0.22
# The break runs round the edge in this time. The inner dust comes when the lid is this far down.
const BREAKS_ROUND_S := 0.45
const INNER_FROM := 0.55
const BITS := 64
const FALL_MPS2 := 20.0

var _ground
var _low := Vector2.ZERO
var _high := Vector2.ZERO
var _middle := Vector2.ZERO
var _share := 0.0
var _seen_share := 0.0
var _moved := false
var _edge := Transform3D.IDENTITY
var _age := 0.0
var _player
# By plate: the node, its middle on the old floor, how it lies in the end, when it starts, how far across it is, and how
# far a ball has laid it down.
var _plates: Array[Dictionary] = []
var _dark: MeshInstance3D
# `sinks` is how deep a heap goes before a ball. A plate has `laid` instead, the drawing of it laid down.
# The broken edge, point by point, and the height of the old floor there.
var _lip := PackedVector3Array()
var _dust: MultiMeshInstance3D
var _cloud_at := PackedVector3Array()
var _born := PackedFloat32Array()
var _bits: MultiMeshInstance3D
var _bit_born := PackedFloat32Array()
var _bit_at := PackedVector3Array()
var _next_bit := 0


# All of it as a list of small pieces of work, to be done in this order. `ground` is the ground of the hole, `heights` the
# grid of the park, `look` its paint.
func begin(ground, heights: PackedFloat32Array, look: Material, dust: Color) -> Array[Callable]:
	name = "Break"
	visible = false
	set_physics_process(false)
	set_process(false)
	_ground = ground
	_low = ground.low
	_high = ground.high
	_middle = (_low + _high) * 0.5
	var dark := CraftPropMeshes.weathered_material(dust.darkened(0.85), 0.95, 0.0, 0.0, "cavein_soil", false)
	var steps: Array[Callable] = [func() -> void: _edge = _old_edge()]
	steps.append_array(_ledge_steps(look))
	steps.append_array(_plate_steps(ParkTerrain.piece_material(look)))
	steps.append_array(_heap_steps(ParkTerrain.piece_material(look)))
	steps.append_array(_dark_steps(dark))
	steps.append_array(_crack_steps(heights, dark))
	steps.append(func() -> void:
		_build_dust(dust)
		_build_bits(look))
	return steps


# `work` for every number below `count`, so many in one step.
static func _by(count: int, at_once: int, work: Callable) -> Array[Callable]:
	var steps: Array[Callable] = []
	for from in range(0, count, at_once):
		steps.append(func() -> void:
			for i in range(from, mini(from + at_once, count)):
				work.call(i))
	return steps


# The ball that plates give way to.
func watch(player) -> void:
	_player = player


# The lid is this share of its way down. 0 closes the floor again.
func sink_to(share: float) -> void:
	if share <= 0.0:
		for plate in _plates:
			plate.flat = 0.0
		_born.fill(INF)
		_bit_born.fill(-INF)
		_seen_share = 0.0
	_moved = _moved or share != _share
	_share = share
	visible = share > 0.0
	set_physics_process(visible)
	set_process(visible)


# The lid sinks by the tick, but what is drawn of it is only set when a picture is made.
func _process(_delta: float) -> void:
	if _moved:
		_moved = false
		_dark.transform = _edge * Transform3D(Basis.from_scale(Vector3(1.0, _share, 1.0)), Vector3.ZERO) * _edge.affine_inverse()
		for plate in _plates:
			_pose(plate)
	var flying := _pose_dust()
	flying = _pose_bits() or flying
	if not flying and _seen_share == _share:
		set_process(false)


func _physics_process(delta: float) -> void:
	_age += delta
	if _share > _seen_share:
		_throw_up()
	_seen_share = _share
	if _player != null and is_instance_valid(_player):
		_give_way(delta)


# --- plates ---

func _plate_steps(paint: Material) -> Array[Callable]:
	var low := _low + Vector2.ONE * LEDGE_AT_LEAST_M
	var high := _high - Vector2.ONE * LEDGE_AT_LEAST_M
	var count := Vector2i(((high - low) / PLATE_M).round())
	var step := (high - low) / Vector2(count)
	var seeds: Array[Vector2] = []
	for j in count.y:
		for i in count.x:
			var at := low + (Vector2(i, j) + Vector2.ONE * 0.5) * step
			seeds.append(at + (Vector2(_dice(at, 1), _dice(at, 2)) - Vector2.ONE * 0.5) * 2.0 * STRAY * step)
	var steps: Array[Callable] = []
	for k in seeds.size():
		# What the steps of one plate hand on.
		var made := {}
		steps.append(func() -> void:
			var outline: Array[Vector2] = [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]
			for other in seeds:
				if other != seeds[k] and other.distance_to(seeds[k]) < PLATE_M * 3.0:
					outline = _nearer(outline, seeds[k], other)
			var centre := Vector2.ZERO
			for corner in outline:
				centre += corner / outline.size()
			made.centre = centre
			made.torn = _torn(outline))
		steps.append(func() -> void: made.mesh = _plate_mesh(made.torn, made.centre, lerpf(PLATE_THICK_M.x, PLATE_THICK_M.y, _dice(made.centre, 3))))
		steps.append(func() -> void:
			var plate := _plate(made.torn, made.centre)
			plate.view = _view("Plate_%d" % k, made.mesh, paint)
			plate.view.set_instance_shader_parameter("rest", plate.at)
			plate.mesh = made.mesh
			add_child(plate.view)
			made.plate = plate
			_plates.append(plate))
		steps.append(func() -> void: made.plate.laid = _laid_mesh(made.plate, made.torn))
		steps.append_array(_way_steps(made))
	return steps


# How a plate falls and lies.
func _plate(torn: Array[Vector2], centre: Vector2) -> Dictionary:
	var across := 0.0
	for corner in torn:
		across = maxf(across, corner.distance_to(centre))
	var out := ((centre - _middle) / (_high - _low) * 2.0).abs()
	var edge := maxf(out.x, out.y)
	var turn := TAU * _dice(centre, 4)
	# By the ledge a plate leans on it, elsewhere it lies as it fell.
	var lean := Vector2.RIGHT.rotated(turn).lerp((_middle - centre).normalized(), smoothstep(0.45, 0.8, edge)).normalized()
	var axis := Vector3(lean.y, 0.0, -lean.x)
	var hangs := edge > 0.62 and _dice(centre, 21) < HANGS
	return {"hangs": hangs, "at": Vector3(centre.x, _ground.old_at(centre), centre.y),
			"lies": centre + (_middle - centre).normalized() * SLIDES_IN_M * edge,
			"tilt": Basis(axis, -deg_to_rad(lerpf(HANGS_DEG.x if hangs else TILT_DEG.x, HANGS_DEG.y if hangs else TILT_DEG.y, _dice(centre, 5)))),
			"over": lerpf(HANGS_UNDER_M.x, HANGS_UNDER_M.y, _dice(centre, 6)) if hangs else lerpf(LIES_OVER_M.x, LIES_OVER_M.y, _dice(centre, 6)),
			"starts": STARTS_LAST * clampf(edge * 0.8 + 0.3 * _dice(centre, 7), 0.0, 1.0), "across": across, "flat": 0.0, "sinks": 0.0,
			"worn": 1.0 if hangs else WORN}


# The way of a piece from the old floor to where it lies.
func _way_steps(made: Dictionary) -> Array[Callable]:
	return _by(STEPS + 1, 9, func(k: int) -> void:
		if k == 0:
			made.plate.way = [] as Array[Transform3D]
		made.plate.way.append(_stand(made.plate, float(k) / STEPS, 0.0)))


# A plate that a ball has laid down: broken to the bend of the ground under it. It stands in the hole as it is when the
# lid is down, and sinks with the dark ground. Its corners are given from where the plate lies, as its own mesh has them
# from its middle, so that the paint of the two is the same.
func _laid_mesh(plate: Dictionary, torn: Array[Vector2]) -> ArrayMesh:
	var faces := Faces.new()
	var lies := _stand(plate, 1.0, 1.0)
	var home: Vector3 = plate.at
	var from := Vector3(plate.lies.x, home.y, plate.lies.y)
	var middle := _on_floor(lies.origin)
	var edge := PackedVector3Array()
	var inner := PackedVector3Array()
	for corner in torn:
		var at := lies * (Vector3(corner.x, _ground.old_at(corner), corner.y) - home)
		inner.append(_on_floor(middle.lerp(at, 0.55)) - from)
		edge.append(_on_floor(at) - from)
	middle -= from
	for i in torn.size():
		var k := (i + 1) % torn.size()
		faces.add(middle, inner[i], inner[k], Vector3.UP)
		faces.add(inner[i], edge[i], edge[k], Vector3.UP)
		faces.add(inner[i], edge[k], inner[k], Vector3.UP)
		var out := (edge[i] + edge[k]) * 0.5 - middle
		faces.add(edge[i], edge[i] + Vector3.DOWN * 0.2, edge[k] + Vector3.DOWN * 0.2, out)
		faces.add(edge[i], edge[k] + Vector3.DOWN * 0.2, edge[k], out)
	return faces.mesh()


func _on_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, _ground.floor_at(Vector2(at.x, at.z), 1.0) + FLAT_OVER_M, at.z)


# The part of a plate that lies nearer to its own middle than to another's.
static func _nearer(outline: Array[Vector2], own: Vector2, other: Vector2) -> Array[Vector2]:
	var way := (other - own).normalized()
	var limit := (own + other).dot(way) * 0.5
	var out: Array[Vector2] = []
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var past_a := a.dot(way) - limit
		var past_b := b.dot(way) - limit
		if past_a <= 0.0:
			out.append(a)
		if (past_a < 0.0) != (past_b < 0.0) and not is_equal_approx(past_a, past_b):
			out.append(a.lerp(b, past_a / (past_a - past_b)))
	return out


# A broken edge. Where it goes depends on the place alone, so two plates that share it fit each other.
func _torn(outline: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var parts := maxi(1, roundi(a.distance_to(b) / TORN_STEP_M))
		for k in parts:
			var at := a.lerp(b, float(k) / parts) if a < b else b.lerp(a, float(parts - k) / parts)
			at += (Vector2(_dice(at, 8), _dice(at, 9)) - Vector2.ONE * 0.5) * TORN_M * (1.0 if k > 0 else 0.5)
			out.append(at.clamp(_low + Vector2.ONE * 0.2, _high - Vector2.ONE * 0.2))
	return out


func _plate_mesh(outline: Array[Vector2], centre: Vector2, thick: float) -> ArrayMesh:
	var faces := Faces.new()
	var at_y: float = _ground.old_at(centre)
	var rings: Array[PackedVector3Array] = [PackedVector3Array()]
	for corner in outline:
		var from := corner - centre
		from *= 1.0 - GAP_M / maxf(from.length(), GAP_M * 2.0)
		rings[0].append(Vector3(from.x, _ground.old_at(corner) - at_y, from.y))
	for b in BEDS.size():
		var bed: Vector2 = BEDS[b]
		var ring := PackedVector3Array()
		for i in outline.size():
			var top := rings[0][i]
			var inward := -Vector3(top.x, 0.0, top.z).normalized()
			var rough := (Vector3(_dice(outline[i], 30 + b * 3), _dice(outline[i], 31 + b * 3), _dice(outline[i], 32 + b * 3)) - Vector3.ONE * 0.5) * 2.0 * BED_ROUGH_M
			ring.append(top + Vector3.DOWN * thick * bed.x + inward * bed.y * thick + rough * Vector3(1.0, 0.6, 1.0))
		rings.append(ring)
	for i in outline.size():
		var k := (i + 1) % outline.size()
		var out := rings[0][i] + rings[0][k]
		out.y = 0.0
		faces.add(Vector3.ZERO, rings[0][i], rings[0][k], Vector3.UP)
		for b in BEDS.size():
			_wall(faces, rings[b], rings[b + 1], i, k, out)
		faces.add(Vector3.DOWN * thick, rings[-1][i], rings[-1][k], Vector3.DOWN)
	return faces.mesh()


# The square between two rings of corners. Every second one is cut the other way.
static func _wall(faces: Faces, upper: PackedVector3Array, lower: PackedVector3Array, i: int, k: int, out: Vector3) -> void:
	if i % 2 == 0:
		faces.add(upper[i], lower[i], lower[k], out)
		faces.add(upper[i], lower[k], upper[k], out)
	else:
		faces.add(upper[i], lower[i], upper[k], out)
		faces.add(upper[k], lower[i], lower[k], out)


# Where a plate is, by how far the lid is down and how far a ball has laid it down.
func _pose(plate: Dictionary) -> void:
	var view: MeshInstance3D = plate.view
	var laid_down: bool = plate.flat >= 1.0 and plate.has("laid")
	if plate.has("laid"):
		var shown: Mesh = plate.laid if laid_down else plate.mesh
		if view.mesh != shown:
			view.mesh = shown
	if laid_down:
		view.transform = _dark.transform * Transform3D(Basis.IDENTITY, Vector3(plate.lies.x, plate.at.y, plate.lies.y))
	elif plate.flat > 0.0:
		view.transform = _stand(plate, _share, plate.flat)
	else:
		var way: Array[Transform3D] = plate.way
		var at := _share * STEPS
		var k := mini(int(at), STEPS - 1)
		view.transform = way[k].interpolate_with(way[k + 1], at - k)


func _stand(plate: Dictionary, share: float, flat: float) -> Transform3D:
	var along := clampf((share - plate.starts) / FALLS, 0.0, 1.0)
	# It lets go slowly and falls.
	var fallen := along * along * (3.0 - 2.0 * along)
	var home: Vector3 = plate.at
	var where := Vector2(home.x, home.z).lerp(plate.lies, fallen * (flat if plate.hangs else 1.0))
	var solid: float = _ground.floor_at(where, share)
	var stands: float = _ground.old_at(where) - plate.over if plate.hangs else solid + plate.over
	var lies := lerpf(stands, solid + FLAT_OVER_M - plate.sinks, flat)
	var y := maxf(lerpf(home.y, lies, fallen), solid) if along < 1.0 else lies
	# On its way it stands up much further than it comes to lie.
	var stands_up := fallen + TIPS * sin(along * PI) * (1.0 - along)
	var tilt := _turned(plate.tilt, stands_up * (1.0 - flat))
	var slope := Basis(Quaternion(Vector3.UP, _slope(where, share))) if fallen > 0.0 else Basis.IDENTITY
	# The mesh follows the slope of the old floor by itself.
	var under := Basis.IDENTITY.slerp(slope * _edge.basis.inverse(), fallen * (flat if plate.hangs else 1.0))
	return Transform3D((tilt * under).scaled_local(Vector3.ONE * lerpf(1.0, plate.worn, fallen)), Vector3(where.x, y, where.y))


# So many times a turn, more than once too.
static func _turned(turn: Basis, times: float) -> Basis:
	var by := turn.get_rotation_quaternion()
	return Basis(by.get_axis(), by.get_angle() * times) if by.get_angle() > 0.001 else turn


func _slope(at: Vector2, share: float) -> Vector3:
	const E := 0.8
	return Vector3(float(_ground.floor_at(at - Vector2(E, 0.0), share)) - float(_ground.floor_at(at + Vector2(E, 0.0), share)), 2.0 * E,
			float(_ground.floor_at(at - Vector2(0.0, E), share)) - float(_ground.floor_at(at + Vector2(0.0, E), share))).normalized()


# The plane of the edge of the hole, at a corner of it.
func _old_edge() -> Transform3D:
	var at := (_low + _high) * 0.5
	var up := Vector3(_ground.old_at(at - Vector2.RIGHT) - _ground.old_at(at + Vector2.RIGHT), 2.0,
			_ground.old_at(at - Vector2.DOWN) - _ground.old_at(at + Vector2.DOWN)).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, up)), Vector3(_low.x, _ground.old_at(_low), _low.y))


# Heaps come down between the plates and sink away before a ball.
func _heap_steps(paint: Material) -> Array[Callable]:
	var model := {}
	var corners := PackedVector3Array()
	var faces := Faces.new()
	var steps: Array[Callable] = [func() -> void: corners.append_array(Scatter.model_faces(HEAP))]
	for part in HEAP_PARTS:
		steps.append(func() -> void:
			var many := ceili(corners.size() / 3.0 / HEAP_PARTS)
			for k in range(part * many * 3, mini((part + 1) * many * 3, corners.size()), 3):
				faces.put(corners[k], corners[k + 1], corners[k + 2]))
	steps.append(func() -> void: model.mesh = faces.mesh())
	for i in HEAPS:
		var made := {}
		steps.append(func() -> void:
			var spot := _somewhere(i * 5 + 2, lerpf(0.25, 0.9, fposmod(float(i) * 0.618, 1.0)))
			var at := Vector2(spot.x, spot.z)
			var tall: float = model.mesh.get_aabb().end.y
			var size := lerpf(HEAP_SIZE.x, HEAP_SIZE.y, _dice(at, 22))
			var view := _view("Heap_%d" % i, model.mesh, paint)
			view.set_instance_shader_parameter("rest", spot)
			add_child(view)
			made.plate = {"view": view, "hangs": false, "at": spot + Vector3.DOWN * tall * size, "lies": at,
					"tilt": Basis(Vector3.UP, TAU * _dice(at, 23)), "over": -0.05, "starts": STARTS_LAST * _dice(at, 24),
					"across": 1.6 * size, "flat": 0.0, "sinks": tall * size, "worn": size}
			_plates.append(made.plate))
		steps.append_array(_way_steps(made))
	return steps


# The solid ground in the hole, as it lies when the lid is down.
func _dark_steps(paint: Material) -> Array[Callable]:
	var count := Vector2i(((_high - _low) / DARK_STEP_M).round())
	var corners := PackedVector3Array()
	var faces := Faces.new()
	var wide := count.x + 1
	var steps := _by(count.y + 1, 1, func(j: int) -> void:
		for i in wide:
			var at := _low + Vector2(i, j) * DARK_STEP_M
			at = (at + (Vector2(_dice(at, 25), _dice(at, 26)) - Vector2.ONE * 0.5) * DARK_STEP_M * 0.6).clamp(_low, _high)
			corners.append(Vector3(at.x, _ground.floor_at(at, 1.0) + DARK_OVER_M, at.y)))
	steps.append_array(_by(count.y, 1, func(j: int) -> void:
		for i in count.x:
			var k := j * wide + i
			var deep := 0.0
			for c: int in [k, k + 1, k + wide, k + wide + 1]:
				deep = maxf(deep, _ground.old_at(Vector2(corners[c].x, corners[c].z)) - corners[c].y)
			if deep > DARK_FROM_M * lerpf(0.7, 1.5, _dice(Vector2(i, j) * 0.2, 27)):
				faces.put(corners[k], corners[k + 1], corners[k + wide + 1])
				faces.put(corners[k], corners[k + wide + 1], corners[k + wide])))
	steps.append(func() -> void:
		_dark = _view("Dark", faces.mesh(), paint)
		add_child(_dark))
	return steps


func _give_way(delta: float) -> void:
	var ball: Vector3 = _player.ball_position()
	var from := Vector2(ball.x, ball.z)
	if not Rect2(_low, _high - _low).grow(20.0).has_point(from):
		return
	var velocity: Vector3 = _player.planar_velocity()
	var to := from + Vector2(velocity.x, velocity.z) * AHEAD_S
	for plate in _plates:
		if plate.flat >= 1.0:
			continue
		var at: Vector3 = (plate.view as Node3D).position
		var spot := Vector2(at.x, at.z)
		if plate.flat > 0.0 or Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot) < plate.across + NEAR_M:
			plate.flat = minf(1.0, plate.flat + delta / LIES_DOWN_S)
			_pose(plate)


# --- the ledge and the cracks ---

# Points round the hole, on its edge, in the order of the outline of a plate.
func _round(step_m: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var corners := [_low, Vector2(_high.x, _low.y), _high, Vector2(_low.x, _high.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var parts := roundi(a.distance_to(b) / step_m)
		for k in parts:
			out.append(a.lerp(b, float(k) / parts))
	return out


# The torn rest of the old floor, from the edge of the hole in to where the bank under it has gone too deep.
func _ledge_steps(look: Material) -> Array[Callable]:
	var edge := _round(LEDGE_STEP_M)
	var faces := Faces.new()
	var rim := PackedVector3Array()
	var rings: Array[PackedVector3Array] = [PackedVector3Array()]
	for bed: Vector2 in BEDS:
		rings.append(PackedVector3Array())
	var steps := _by(edge.size(), 12, func(i: int) -> void:
		var at := edge[i]
		rim.append(Vector3(at.x, _ground.old_at(at) - LEDGE_UNDER_M, at.y))
		# Broad teeth with small ones on them.
		var wide := 0.5 + 0.32 * sin(float(i) * 0.83 + 1.7) * sin(float(i) * 0.29) + 0.5 * (_dice(at, 13) - 0.5)
		var over := lerpf(LEDGE_OVER_M.x, LEDGE_OVER_M.y, clampf(wide, 0.0, 1.0))
		var way := (_middle - at).normalized()
		var inner := at.clamp(_low + Vector2.ONE * LEDGE_AT_LEAST_M, _high - Vector2.ONE * LEDGE_AT_LEAST_M)
		while _ground.deep_at(inner) < over:
			inner += way * 0.12
		var lip := Vector3(inner.x, _ground.old_at(inner) - LEDGE_UNDER_M, inner.y)
		rings[0].append(lip)
		_lip.append(lip)
		for b in BEDS.size():
			var rough := (Vector3(_dice(at, 40 + b * 3), _dice(at, 41 + b * 3), _dice(at, 42 + b * 3)) - Vector3.ONE * 0.5) * 2.0 * BED_ROUGH_M
			rings[b + 1].append(lip + Vector3.DOWN * LEDGE_THICK_M * BEDS[b].x - Vector3(way.x, 0.0, way.y) * BEDS[b].y * LEDGE_THICK_M + rough * Vector3(1.0, 0.6, 1.0)))
	steps.append_array(_by(edge.size(), 14, func(i: int) -> void:
		var k := (i + 1) % edge.size()
		var out := Vector3(_middle.x, 0.0, _middle.y) - (rings[0][i] + rings[0][k]) * 0.5
		out.y = 0.0
		faces.add(rim[i], rim[k], rings[0][k], Vector3.UP)
		faces.add(rim[i], rings[0][k], rings[0][i], Vector3.UP)
		for b in BEDS.size():
			_wall(faces, rings[b], rings[b + 1], i, k, out)))
	steps.append(func() -> void: add_child(_view("Ledge", faces.mesh(), look)))
	return steps


# A few dark lines that run out of the hole over the ledge and the ground that stays, wide at the hole and thin at their
# end. Some split on the way, and the branch starts in the line it leaves.
func _crack_steps(heights: PackedFloat32Array, paint: Material) -> Array[Callable]:
	var faces := Faces.new()
	var steps := _by(CRACKS, 1, func(n: int) -> void:
		var at := _lip[posmod(roundi((n + 0.6 * (_dice(Vector2(n, 1.0), 17) - 0.5)) * _lip.size() / CRACKS), _lip.size())]
		var from := Vector2(at.x, at.z)
		var way := (from - _middle).normalized()
		var long := lerpf(CRACK_M.x, CRACK_M.y, _dice(from, 18))
		var line := _crack(faces, heights, from - way * CRACK_FROM_M, way, long, CRACK_WIDE_M)
		if _dice(from, 28) < CRACK_SPLITS:
			var k := int(line.size() * CRACK_SPLITS_AT)
			var side := 1.0 if _dice(from, 29) < 0.5 else -1.0
			_crack(faces, heights, line[k], (line[k + 1] - line[k]).normalized().rotated(side * 0.75), long * 0.45, CRACK_WIDE_M * (1.0 - CRACK_SPLITS_AT) * 0.8))
	steps.append(func() -> void:
		var cracks := _view("Cracks", faces.mesh(), paint)
		cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cracks))
	return steps


# One line of them. It turns left and right about its way and never back.
func _crack(faces: Faces, heights: PackedFloat32Array, from: Vector2, way: Vector2, long: float, wide_m: float) -> Array[Vector2]:
	var line: Array[Vector2] = [from]
	var parts := maxi(3, roundi(long / CRACK_STEP_M))
	for k in parts:
		var turn := (_dice(line[-1], 20) * 0.6 + 0.4) * CRACK_TURNS * (1.0 if k % 2 == 0 else -1.0)
		line.append(line[-1] + way.rotated(turn) * long / parts)
	var before: Array[Vector3] = []
	for k in line.size():
		var along := (line[mini(k + 1, parts)] - line[maxi(k - 1, 0)]).normalized()
		var side := along.orthogonal() * wide_m * 0.5 * (1.0 - float(k) / parts) * lerpf(0.75, 1.2, _dice(line[k], 19))
		var now: Array[Vector3] = [_on_ground(heights, line[k] - side), _on_ground(heights, line[k] + side)]
		if k > 0:
			faces.add(before[0], now[0], now[1], Vector3.UP)
			faces.add(before[0], now[1], before[1], Vector3.UP)
		before = now
	return line


static func _on_ground(heights: PackedFloat32Array, at: Vector2) -> Vector3:
	var grid := (at + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP
	var cell := Vector2i(grid.floor())
	var f := grid - Vector2(cell)
	var k := cell.y * ParkTerrain.SIDE + cell.x
	return Vector3(at.x, lerpf(lerpf(heights[k], heights[k + 1], f.x),
			lerpf(heights[k + ParkTerrain.SIDE], heights[k + ParkTerrain.SIDE + 1], f.x), f.y) + CRACK_OVER_M, at.y)


# --- dust and stones ---

func _build_dust(tint: Color) -> void:
	_dust = CaveInView.dust_clouds(EDGE_CLOUDS + INNER_CLOUDS)
	_dust.name = "Dust"
	_dust.custom_aabb = _bounds()
	_dust.visible = false
	add_child(_dust)
	for i in EDGE_CLOUDS + INNER_CLOUDS:
		_dust.multimesh.set_instance_color(i, tint.lightened(0.12).srgb_to_linear())
		var at := _lip[i * _lip.size() / EDGE_CLOUDS] if i < EDGE_CLOUDS else _somewhere(i * 7, 0.45)
		_cloud_at.append(at + Vector3(_dice(Vector2(at.x, at.z), 50) - 0.5, 0.0, _dice(Vector2(at.x, at.z), 51) - 0.5) * 2.0 * CLOUD_STRAYS_M)
	_born.resize(EDGE_CLOUDS + INNER_CLOUDS)
	_born.fill(INF)


func _build_bits(look: Material) -> void:
	_bits = MultiMeshInstance3D.new()
	_bits.name = "Stones"
	_bits.multimesh = MultiMesh.new()
	_bits.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_bits.multimesh.mesh = Scatter.kit_mesh("rubble")
	_bits.multimesh.instance_count = BITS
	_bits.material_override = look
	_bits.custom_aabb = _bounds()
	_bits.visible = false
	add_child(_bits)
	_bit_born.resize(BITS)
	_bit_born.fill(-INF)
	for i in BITS:
		_bit_at.append(_somewhere(i * 3 + 1, lerpf(0.35, 0.95, fposmod(float(i) * 0.73, 1.0))))


func _bounds() -> AABB:
	return AABB(Vector3(_low.x, _ground.old_at(_middle) - 8.0, _low.y), Vector3(_high.x - _low.x, 16.0, _high.y - _low.y)).grow(6.0)


# As the floor breaks, dust runs once round the edge. Where the plates come down a little more follows. Stones are thrown
# up from between them all the while.
func _throw_up() -> void:
	var first := _seen_share <= 0.0
	if first:
		for i in EDGE_CLOUDS:
			_born[i] = _age + BREAKS_ROUND_S * absf(2.0 * i / EDGE_CLOUDS - 1.0)
	if _seen_share < INNER_FROM and _share >= INNER_FROM:
		for i in INNER_CLOUDS:
			_born[EDGE_CLOUDS + i] = _age + 0.09 * i
	for n in (14 if first else 1):
		if not first and _age - _bit_born[posmod(_next_bit - 1, BITS)] < 0.05:
			break
		_bit_born[_next_bit] = _age + 0.015 * n
		_next_bit = (_next_bit + 1) % BITS


# A place in the hole, `out` of the way from its middle to its edge.
func _somewhere(i: int, out: float) -> Vector3:
	var turn := float(i) * 2.399
	var at := _middle + (Vector2(cos(turn), sin(turn)) * 1.25).clamp(-Vector2.ONE, Vector2.ONE) * (_high - _low) * 0.5 * out
	return Vector3(at.x, _ground.old_at(at), at.y)


# True while any of it is in the air.
func _pose_dust() -> bool:
	var flying := false
	var calm := MotionPrefs.reduced_motion
	var clouds := _dust.multimesh
	for i in _born.size():
		var by_edge := i < EDGE_CLOUDS
		var odd := fposmod(float(i) * 0.618, 1.0)
		var life := (_age - _born[i]) / lerpf(CLOUD_S.x, CLOUD_S.y, odd)
		if life <= 0.0 or life >= 1.0:
			flying = flying or (life <= 0.0 and life > -INF)
			clouds.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
			clouds.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _cloud_at[i]))
			continue
		flying = true
		var spread := 0.6 if calm else 1.0 - pow(1.0 - life, 2.2)
		var most := EDGE_CLOUD_M if by_edge else INNER_CLOUD_M
		var wide := lerpf(most.x, most.y, fposmod(float(i) * 0.414, 1.0)) * lerpf(0.6, 1.0, spread)
		var stands := fposmod(float(i) * 0.7549, 1.0)
		var tall := minf(wide * lerpf(CLOUD_LOW.x, CLOUD_LOW.y, stands), CLOUD_TALL_M) * lerpf(0.5, 1.1, spread)
		clouds.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(wide, tall, wide)),
				_cloud_at[i] + Vector3.UP * (tall * 0.36 + spread * lerpf(0.2, 1.1, stands) - (0.0 if by_edge else _share * 1.4))))
		var thick := (lerpf(EDGE_ALPHA.x, EDGE_ALPHA.y, odd) if by_edge else INNER_ALPHA) * smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.35, 1.0, life))
		clouds.set_instance_custom_data(i, Color(0.2 if calm else lerpf(0.09, 0.45, life), float(i) * 0.137, thick, 0.0))
	_dust.visible = flying
	return flying


func _pose_bits() -> bool:
	var flying := false
	for i in BITS:
		var t := _age - _bit_born[i]
		if t > 1.4 and not _bits.visible:
			continue
		var from := _bit_at[i]
		var up := lerpf(4.0, 9.5, fposmod(float(i) * 0.317, 1.0))
		var y := up * t - 0.5 * FALL_MPS2 * t * t
		var pose := Transform3D(Basis.from_scale(Vector3.ZERO), from)
		if t > 0.0 and y > -2.6:
			flying = true
			var spin := 0.0 if MotionPrefs.reduced_motion else t * lerpf(3.0, 9.0, fposmod(float(i) * 0.91, 1.0))
			pose = Transform3D(Basis(Vector3(cos(i), 0.4, sin(i)).normalized(), spin).scaled(Vector3.ONE * lerpf(0.18, 0.62, pow(fposmod(float(i) * 0.557, 1.0), 2.0))),
					from + Vector3(cos(i * 1.7) * t, y, sin(i * 1.7) * t))
		_bits.multimesh.set_instance_transform(i, pose)
	_bits.visible = flying
	return flying


static func _view(view_name: String, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = view_name
	view.mesh = mesh
	view.material_override = paint
	return view


static func _dice(at: Vector2, salt: int) -> float:
	return float(hash(Vector3i(roundi(at.x * 50.0), roundi(at.y * 50.0), salt)) % 1000) / 1000.0
