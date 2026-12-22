extends AnimatableBody3D

# The lid over a floor that can open. It hangs on a hinge at its far side. When the floor opens it first gives a little,
# then tips, and still carries what lies on it, so a ball rolls off with it. After that nothing holds a ball there.

const GIVE_S := 0.6
# How far it tips while it carries. A steeper tip would drop faster than a ball falls.
const TIP_RAD := 0.2
const SAG_SHARE := 0.12

var open := false
var hinge := Vector3.ZERO
var axis := Vector3.RIGHT
var _shape: CollisionShape3D
var _t := -1.0


# `faces` in world space, `frame` the stamp frame of the hole.
func setup(faces: PackedVector3Array, frame: Dictionary) -> void:
	var along: Vector2 = frame["along"]
	var end: Vector2 = frame["at"] + along * float(frame["length"]) * 0.5
	var heights := PackedFloat32Array()
	for p in faces:
		if (Vector2(p.x, p.z) - end).dot(along) > 0.0:
			heights.append(p.y)
	heights.sort()
	hinge = Vector3(end.x, (heights[0] + heights[-1]) * 0.5, end.y)
	axis = Vector3(frame["across"].x, 0.0, frame["across"].y)
	var own := PackedVector3Array()
	for p in faces:
		own.append(p - hinge)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(own)
	_shape = CollisionShape3D.new()
	_shape.shape = shape
	add_child(_shape)
	sync_to_physics = false
	position = hinge


func give_way() -> void:
	if _t < 0.0:
		_t = 0.0


func giving() -> bool:
	return _t >= 0.0 and not open


# How far it has tipped so far, in radians.
func tipped() -> float:
	var t := clampf(_t, 0.0, 1.0)
	return TIP_RAD * (SAG_SHARE * smoothstep(0.0, 0.3, t) + (1.0 - SAG_SHARE) * t * t)


func step(delta: float) -> void:
	if not giving():
		return
	_t = minf(_t + delta / GIVE_S, 1.0)
	basis = Basis(axis, -tipped())
	if _t >= 1.0:
		open = true
		collision_layer = 0
		_shape.set_deferred("disabled", true)
