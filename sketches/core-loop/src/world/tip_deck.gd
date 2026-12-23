extends AnimatableBody3D

# A piece of deck on a hinge. It lies level with the ground until the weights on it are gone. Then its far end comes
# up and stays up, as a ramp. Its sides and its end slope down to the ground, so a ball is never stopped by them.
# One that stands is a tall stack on the same hinge: it falls over instead, and lies as that ramp.

const RISE_S := 0.9
const FALL_S := 1.3
const UPRIGHT := deg_to_rad(88.0)
const THICK_M := 3.0
# While it is down it lies this far under the ground, and nothing touches it.
const SUNK_M := 0.02
# The ramp starts under the ground in front of the hinge, so there is no edge where a ball rolls onto it.
const LEAD_M := 3.0
const BURIED_M := 0.8
# How far its sides and its end reach out for each metre it is high.
const SKIRT_OUT := 2.4

var width := 0.0
var length := 0.0
var rise := 0.0
var stands := false
var _seat := Transform3D.IDENTITY
var _t := -1.0
var _heap: CollisionShape3D


# `at` is the middle of the hinge, `size` how wide and how long the deck is, `yaw` the way the ramp leads.
func setup(at: Vector2, size: Vector2, yaw: float, up: float, height: Callable, upright := false) -> void:
	width = size.x
	length = size.y
	rise = up
	stands = upright
	var along := Vector3(sin(yaw), 0.0, cos(yaw))
	var across := Vector3(along.z, 0.0, -along.x)
	var hinge := Vector3(at.x, 0.0, at.y)
	var on_ground := func(p: Vector3) -> Vector3:
		return Vector3(p.x, float(height.call(p.x, p.z)), p.z)
	var middle: Vector3 = on_ground.call(hinge)
	var z: Vector3 = ((on_ground.call(hinge + along * length) as Vector3) - middle).normalized()
	var x: Vector3 = ((on_ground.call(hinge + across * width * 0.5) as Vector3) - (on_ground.call(hinge - across * width * 0.5) as Vector3)).normalized()
	if stands:
		z = along
		x = across
	var y := z.cross(x).normalized()
	_seat = Transform3D(Basis(y.cross(z).normalized(), y, z), middle)
	sync_to_physics = false
	collision_layer = 1 if stands else 0
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = corners()
	shape.shape = hull
	add_child(shape)
	if stands:
		# What it lies on, down to the ground, so nothing rolls in under it.
		_heap = CollisionShape3D.new()
		var fill := ConvexPolygonShape3D.new()
		fill.points = heap()
		_heap.shape = fill
		_heap.disabled = true
		add_child(_heap)
	_pose(0.0)


# The top (four corners, hinge side first), then the feet of the slopes around it. A fallen stack has no slopes.
func corners() -> PackedVector3Array:
	if stands:
		var slab := PackedVector3Array()
		for y: float in [0.0, -THICK_M]:
			for z: float in [-LEAD_M, length]:
				slab.append_array([Vector3(-width * 0.5, y, z), Vector3(width * 0.5, y, z)])
		return slab
	var out_to := length * sin(rise) * SKIRT_OUT
	var ground := Basis(Vector3.RIGHT, rise)
	var half := width * 0.5
	var out := PackedVector3Array([Vector3(-half, 0, -LEAD_M), Vector3(half, 0, -LEAD_M), Vector3(-half, 0, length), Vector3(half, 0, length)])
	for foot: Vector3 in [Vector3(-half - BURIED_M, -BURIED_M, -LEAD_M), Vector3(half + BURIED_M, -BURIED_M, -LEAD_M),
			Vector3(-half - out_to - BURIED_M, -BURIED_M, length + out_to + BURIED_M), Vector3(half + out_to + BURIED_M, -BURIED_M, length + out_to + BURIED_M)]:
		out.append(ground * foot)
	return out


func heap() -> PackedVector3Array:
	var ground := Basis(Vector3.RIGHT, rise)
	var out := PackedVector3Array()
	for x: float in [-width * 0.5, width * 0.5]:
		# Its end stands square to the deck, like the boxes that are drawn there.
		out.append_array([Vector3(x, 0, -LEAD_M), Vector3(x, 0, length), ground * Vector3(x, -BURIED_M, -LEAD_M), ground * Vector3(x, -BURIED_M, length / cos(rise))])
	return out


func rise_share() -> float:
	return smoothstep(0.0, 1.0, maxf(_t, 0.0))


func is_up() -> bool:
	return _t >= 1.0


func rise_now() -> void:
	if _t < 0.0:
		_t = 0.0
		collision_layer = 0 if stands else 1


# A ramp that has come down is solid once the ball is not under it.
func step(delta: float, ball := Vector3.INF) -> void:
	if _t >= 1.0 and collision_layer == 0 and not _over(ball):
		collision_layer = 1
		_heap.disabled = false
		var under := get_node_or_null("Heap")
		if under != null:
			under.visible = true
	if _t < 0.0 or _t >= 1.0:
		return
	_t = minf(_t + delta / (FALL_S if stands else RISE_S), 1.0)
	_pose(_t * _t * _t if stands else rise_share())


func _over(ball: Vector3) -> bool:
	if not ball.is_finite():
		return false
	var p := transform.affine_inverse() * ball
	return p.y < 1.0 and p.y > -length and p.z > -LEAD_M - 1.0 and p.z < length + 1.0 and absf(p.x) < width * 0.5 + 1.0


func _pose(share: float) -> void:
	if stands:
		transform = _seat * Transform3D(Basis(Vector3.RIGHT, -lerpf(UPRIGHT, rise, share)), Vector3.ZERO)
		return
	transform = _seat * Transform3D(Basis(Vector3.RIGHT, -rise * share), Vector3.DOWN * SUNK_M * (1.0 - share))
