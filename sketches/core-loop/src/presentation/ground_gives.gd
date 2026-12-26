extends MultiMeshInstance3D

# The ground gives way under a ball that is suddenly heavy: slabs of it tip up in a bowl round the place where the ball will
# be, and for a moment more it breaks on both sides of the ball's way. They sink back. Nothing here touches the ball: a slab
# lies flat wherever the ball is.

const SLABS := 56
# The bowl: how many slabs in each of its rings, how far out, and how high their outer edge stands. They fill their ring.
const RINGS := [[7, 2.4, 0.7], [9, 3.9, 1.2], [11, 5.4, 0.75]]
const FILLS := 0.96
# Then a pair of slabs this often along the way, for so long.
const PAIR_EVERY := 1.7
const PAIR_BESIDE := 1.75
const PAIR_HIGH := 0.8
const BREAKS_S := 1.0
const SLAB := Vector3(1.75, 0.42, 1.5)
const RISES_S := 0.09
const STANDS_S := 0.95
const SINKS_S := 0.6
const RING_LATE := 0.05
# It breaks this far ahead in time, so that the ball is in the middle as it stands.
const AHEAD_S := 0.16
# With its edge nearer than this to the ball's middle a slab lies flat, and from the second on it stands.
const FLAT_M := 1.0
const FREE_M := 1.8
const SUNK := 0.5


class Slab:
	var at := Vector3.ZERO
	var out := Vector3.RIGHT
	var up := Vector3.UP
	var high := 1.0
	var size := 1.0
	var wide := 1.0
	var spin := 0.0
	var born := 0.0


# The ground's height at x, z.
var _ground: Callable
# Where every slab lies now.
var placed: Array[Transform3D] = []
var _slabs: Array[Slab] = []
var _clock := 0.0
var _breaks_until := 0.0
var _next_pair := Vector3.INF
var _strength := 1.0
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	name = "GroundGives"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _block()
	multimesh.instance_count = SLABS
	clear()


# `look` is what the ground here is made of.
func setup(ground: Callable, look: Material) -> void:
	_ground = ground
	material_override = look


func clear() -> void:
	_slabs.clear()
	placed.clear()
	_breaks_until = 0.0
	multimesh.visible_instance_count = 0
	hide()


# `at` is the ball's middle, `velocity` its way, `strength` from 0 to 1.
func give(at: Vector3, velocity: Vector3, strength: float) -> void:
	clear()
	_strength = clampf(strength, 0.0, 1.0)
	_clock = 0.0
	_dice.seed = hash(at.snapped(Vector3.ONE))
	var middle := at + velocity.slide(Vector3.UP) * AHEAD_S
	for ring in RINGS.size():
		var count: int = RINGS[ring][0]
		for i in count:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + _dice.randf_range(-0.12, 0.12)) / count + ring * 0.4)
			_add(middle + way * float(RINGS[ring][1]) * _dice.randf_range(0.95, 1.05), way, RINGS[ring][2], ring * RING_LATE,
				TAU * float(RINGS[ring][1]) / count / SLAB.z * FILLS)
	_breaks_until = BREAKS_S * _strength
	_next_pair = middle
	show()


func _add(at: Vector3, out: Vector3, high: float, late: float, wide := 1.0) -> void:
	if _slabs.size() >= SLABS:
		_slabs.pop_front()
	var slab := Slab.new()
	slab.at = Vector3(at.x, _ground.call(at.x, at.z), at.z)
	var beyond := at + out
	slab.up = (Vector3(beyond.x, _ground.call(beyond.x, beyond.z), beyond.z) - slab.at).normalized().cross(out.cross(Vector3.UP)).normalized()
	if slab.up.y < 0.0:
		slab.up = -slab.up
	slab.out = out.slide(slab.up).normalized()
	slab.high = high * _dice.randf_range(0.8, 1.2) * lerpf(0.5, 1.0, _strength)
	slab.size = _dice.randf_range(0.8, 1.2) * lerpf(0.7, 1.0, _strength)
	slab.wide = wide
	slab.spin = _dice.randf_range(-0.2, 0.2)
	slab.born = _clock + late
	_slabs.append(slab)


func step(delta: float, ball: Vector3, grounded: bool) -> void:
	if not visible:
		return
	_clock += delta
	if grounded and _clock < _breaks_until and ball.distance_to(_next_pair) >= PAIR_EVERY:
		var along := (ball - _next_pair).slide(Vector3.UP).normalized()
		if along != Vector3.ZERO and _next_pair.distance_to(ball) < 12.0:
			var side := along.cross(Vector3.UP)
			for way: Vector3 in [side, -side]:
				_add(ball + way * PAIR_BESIDE, way, PAIR_HIGH, 0.0)
		_next_pair = ball
	var stands := false
	placed.resize(_slabs.size())
	for i in _slabs.size():
		var slab := _slabs[i]
		var share := _share(_clock - slab.born)
		stands = stands or share > 0.0 or _clock < slab.born
		share *= smoothstep(FLAT_M, FREE_M, _off(slab, ball))
		placed[i] = _place(slab, share)
		multimesh.set_instance_transform(i, placed[i])
	multimesh.visible_instance_count = _slabs.size()
	if not stands:
		clear()


# How far the ball's middle is from the slab's edge, seen from above.
static func _off(slab: Slab, ball: Vector3) -> float:
	var way := ball - slab.at
	var beyond := Vector2(absf(way.dot(slab.out)) - SLAB.x * slab.size * 0.5,
			absf(way.dot(slab.up.cross(slab.out))) - SLAB.z * slab.size * slab.wide * 0.5)
	return beyond.max(Vector2.ZERO).length()


static func _share(age: float) -> float:
	if age <= 0.0:
		return 0.0
	return minf(1.0, age / RISES_S) * (1.0 - smoothstep(STANDS_S, STANDS_S + SINKS_S, age))


# The edge toward the ball is pushed in, the other one comes up.
func _place(slab: Slab, share: float) -> Transform3D:
	var tips := atan(slab.high / (SLAB.x * slab.size)) * share
	var side := slab.up.cross(slab.out)
	var turned := Basis(side, -tips) * Basis(slab.up, slab.spin) * Basis(slab.out, slab.up, slab.out.cross(slab.up))
	var up := slab.up * (slab.high * 0.5 * share - (SLAB.y * 0.5 + 0.06) - SUNK * (1.0 - minf(share * 4.0, 1.0)))
	return Transform3D(turned.scaled_local(Vector3(slab.size, slab.size, slab.size * slab.wide)), slab.at + up)


# A broken slab: five uneven corners.
static func _block() -> ArrayMesh:
	var rim: Array[Vector2] = [Vector2(-0.5, -0.42), Vector2(0.1, -0.5), Vector2(0.52, -0.2), Vector2(0.4, 0.44), Vector2(-0.36, 0.5)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := func(i: int) -> Vector3: return Vector3(rim[i % 5].x * SLAB.x, SLAB.y * 0.5, rim[i % 5].y * SLAB.z)
	var low := func(i: int) -> Vector3: return Vector3(rim[i % 5].x * SLAB.x * 0.85, -SLAB.y * 0.5, rim[i % 5].y * SLAB.z * 0.85)
	for i in 5:
		for corner: Vector3 in [Vector3.UP * SLAB.y * 0.5, top.call(i), top.call(i + 1)]:
			tool.add_vertex(corner)
		for corner: Vector3 in [top.call(i), low.call(i), low.call(i + 1), top.call(i), low.call(i + 1), top.call(i + 1)]:
			tool.add_vertex(corner)
		for corner: Vector3 in [Vector3.DOWN * SLAB.y * 0.5, low.call(i + 1), low.call(i)]:
			tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()
