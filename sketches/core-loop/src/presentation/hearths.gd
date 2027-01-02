extends RefCounted
# What a fire in the ground is built of (tools/blender/kilns/hearth.py): a rim of bricks level with the ground, brick between its
# rooms, cast bars over the coals, and a coal hole outside at the end each room is fed from. It is all flat enough to roll over
# and none of it is solid.

const KilnStuff := preload("res://src/world/kiln_stuff.gd")
const PARTS := preload("res://assets/models/kilns/hearth.glb")

# About how large one room is, across and along.
const ROOM_M := Vector2(11.0, 14.0)
const BRICK_M := Vector2(0.8, 0.24)
const JOINT_M := 0.03
# Two rows of bricks end to end would be wider than what lies between two rooms, so these are cut.
const RIB_CUT := 0.75
const BAR_M := 2.0
const BAR_APART_M := 0.95
# How proud each stands of the coals' sheet, which is itself a hand over the ground.
const BRICK_UP_M := -0.005
const BAR_UP_M := 0.015
const HATCH_M := Vector2(2.6, 1.5)
const HATCH_OFF_M := 2.0
const HATCH_UP_M := 0.0
# No coal hole where the ground is less level than this under it.
const HATCH_LEVEL_M := 0.22
# From the edge of the fire.
const NEAR_M := 26.0
const FAR_M := 120.0


# How many rooms a fire of that size has, across and along.
static func rooms(size: Vector3) -> Vector2i:
	return Vector2i(maxi(1, roundi(size.x / ROOM_M.x)), maxi(1, roundi(size.z / ROOM_M.y)))


# The sides it is fed from: one row of rooms from the low side, more from both.
static func feeds(size: Vector3) -> Array[float]:
	var one: Array[float] = [-1.0]
	var both: Array[float] = [-1.0, 1.0]
	return one if rooms(size).y == 1 else both


# How fresh the coal lies at a place, from 0 to 1. The bed's shader draws the same.
static func fresh(size: Vector3, p: Vector2) -> float:
	var many := rooms(size)
	var room := Vector2(size.x / many.x, size.z / many.y)
	var at := (p + Vector2(size.x, size.z) * 0.5) / room
	var in_room := Vector2(fposmod(at.x, 1.0) - 0.5, fposmod(at.y, 1.0) - 0.5)
	var side := -1.0 if floorf(at.y) + 0.5 < many.y * 0.5 + 0.1 else 1.0
	return smoothstep(0.16, 0.46, in_room.y * side * 1.5 - 1.1 * in_room.x * in_room.x)


# `ground` gives the height under a place of the fire, in its own metres.
static func build(r: Dictionary, ground: Callable) -> Node3D:
	var out := Node3D.new()
	out.name = "Hearth"
	var size: Vector3 = r.size
	var model := PARTS.instantiate()
	KilnStuff.dress(model)
	var reach := Vector2(size.x, size.z).length() * 0.5
	_lay(out, model, ["Brick_0", "Brick_1"], bricks(size, ground), reach)
	_lay(out, model, ["Bar_0", "Bar_1"], bars(size, ground), reach)
	_lay(out, model, ["Hatch"], hatches(size, ground), reach)
	model.free()
	return out


# On the ground at p, its x along `way`, leaning as the ground does under its length and its width.
static func _seat(ground: Callable, p: Vector2, way: Vector2, reach: Vector2, up_m: float) -> Transform3D:
	var side := Vector2(-way.y, way.x)
	var a := p + way * reach.x * 0.5
	var b := p - way * reach.x * 0.5
	var c := p + side * reach.y * 0.5
	var d := p - side * reach.y * 0.5
	var x := Vector3(a.x - b.x, ground.call(a) - ground.call(b), a.y - b.y).normalized()
	var z := Vector3(c.x - d.x, ground.call(c) - ground.call(d), c.y - d.y).normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), Vector3(p.x, (ground.call(a) + ground.call(b)) * 0.5, p.y) + y * up_m)


# Along the rim outside of what burns, and between the rooms. Nobody lays them quite true.
static func bricks(size: Vector3, ground: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var half := Vector2(size.x, size.z) * 0.5
	var over := BRICK_M.x
	for side: float in [-1.0, 1.0]:
		_course(out, ground, Vector2(-half.x - over, side * (half.y + over * 0.5)), Vector2(half.x + over, side * (half.y + over * 0.5)), Vector2(0.0, side), 1.0)
		_course(out, ground, Vector2(side * (half.x + over * 0.5), -half.y), Vector2(side * (half.x + over * 0.5), half.y), Vector2(side, 0.0), 1.0)
	var many := rooms(size)
	for i in range(1, many.x):
		var x := (float(i) / many.x - 0.5) * size.x
		_course(out, ground, Vector2(x, -half.y), Vector2(x, half.y), Vector2(1.0, 0.0), RIB_CUT)
	for j in range(1, many.y):
		var z := (float(j) / many.y - 0.5) * size.z
		_course(out, ground, Vector2(-half.x, z), Vector2(half.x, z), Vector2(0.0, 1.0), RIB_CUT)
	return out


static func _course(to: Array[Transform3D], ground: Callable, from: Vector2, end: Vector2, out_way: Vector2, cut: float) -> void:
	var count := maxi(1, roundi(from.distance_to(end) / (BRICK_M.y + JOINT_M)))
	for i in count:
		var odd := fposmod(sin(i * 12.9 + from.x * 3.1 + from.y * 7.7) * 437.5, 1.0)
		var other := fposmod(odd * 71.3, 1.0)
		var p := from.lerp(end, (i + 0.5) / count) + out_way * 0.03 * (other - 0.5)
		var at := _seat(ground, p, out_way.rotated(0.05 * (odd - 0.5)), BRICK_M, BRICK_UP_M - 0.02 * other)
		to.append(at.scaled_local(Vector3(cut, 1.0, from.distance_to(end) / count / (BRICK_M.y + JOINT_M))))


# They run the way the fire is fed, so whoever rakes it draws the rake along them. Heat has sunk and turned some.
static func bars(size: Vector3, ground: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var many := rooms(size)
	var room := Vector2(size.x / many.x, size.z / many.y)
	var row := maxi(2, roundi(room.x / BAR_APART_M))
	var long := maxi(1, roundi(room.y / BAR_M))
	for i in many.x * row:
		if many.x > 1 and i % row == 0 and i > 0:
			continue
		var x := (i / float(row)) * room.x - size.x * 0.5
		if i == 0:
			x += 0.2
		for j in many.y * long:
			var odd := fposmod(sin(i * 12.9 + j * 78.2) * 437.5, 1.0)
			var p := Vector2(x + 0.05 * (odd - 0.5), ((j + 0.5) / long) * room.y - size.z * 0.5)
			var at := _seat(ground, p, Vector2(1.0, 0.0).rotated(0.035 * (odd - 0.5)), Vector2(0.4, BAR_M), BAR_UP_M - 0.035 * odd * odd)
			out.append(at.scaled_local(Vector3(1.0, 1.0, room.y / long / BAR_M)))
	return out


# Beside the end each room is fed from, where the ground is level enough.
static func hatches(size: Vector3, ground: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var many := rooms(size)
	for side in feeds(size):
		for i in many.x:
			var odd := fposmod(sin(i * 5.3 + size.x + side) * 437.5, 1.0)
			var p := Vector2(((i + 0.5) / many.x - 0.5) * size.x + 1.6 * (odd - 0.5), side * (size.z * 0.5 + BRICK_M.x + HATCH_OFF_M))
			var heights: Array[float] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				heights.append(ground.call(p + corner * HATCH_M * 0.5))
			var lean := absf(heights[0] + heights[2] - heights[1] - heights[3])
			if lean < HATCH_LEVEL_M:
				# Its fire is on its -z.
				out.append(_seat(ground, p, Vector2(side, 0.0), HATCH_M, HATCH_UP_M - 0.1))
	return out


static func _lay(to: Node3D, model: Node, levels: Array[String], places: Array[Transform3D], reach: float) -> void:
	for level in levels.size():
		var part: MeshInstance3D = model.find_child(levels[level], true, false)
		var mesh: Mesh = part.mesh.duplicate()
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, part.get_surface_override_material(s))
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = places.size()
		for i in places.size():
			many.set_instance_transform(i, places[i])
		var view := MultiMeshInstance3D.new()
		view.name = levels[level]
		view.multimesh = many
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_begin = (NEAR_M + reach) * level
		view.visibility_range_end = reach + (NEAR_M if level + 1 < levels.size() else FAR_M)
		to.add_child(view)
