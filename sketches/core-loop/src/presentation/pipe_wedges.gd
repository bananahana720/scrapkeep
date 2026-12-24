extends Node3D

# Two wooden wedges that hold a pipe where the ground falls away to one side. On level ground there are none. They are only
# drawn: no ball ever meets them. While the pipe is gone they lie on the upper side of its bed, out of the road.

const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const WOOD := Color(0.56, 0.47, 0.33)
# From its thin end to its thick one, how high that is, and how wide.
const SIZE := Vector3(1.0, 0.8, 0.75)
# From this fall per metre on a pipe would roll by itself.
const STEEP := 0.08
const APART_M := 4.0
const ASIDE_M := 2.6
const HOP_S := 0.75
const HOP_M := 1.9

# Each: [view, where it holds the pipe, where it lies when the pipe is gone].
var _wedges: Array = []
# 0 under the pipe, 1 beside its bed.
var _gone := 0.0


# at: the middle of the pipe on the ground, along: the heading of its axis.
func setup(at: Vector3, along: Vector3, radius: float, floor_at: Callable) -> void:
	var across := along.cross(Vector3.UP).normalized()
	var fall := (_height(floor_at, at - across) - _height(floor_at, at + across)) * 0.5
	if absf(fall) < STEEP:
		return
	var lower := across * signf(fall)
	for side: float in [-1.0, 1.0]:
		var spot := at + along * side * APART_M * 0.5
		var up := PlainShapes.normal(floor_at, spot)
		var down := lower.slide(up).normalized()
		# Its slope touches the round of the pipe: that far from the point under the middle its thin end lies.
		var steep := atan2(SIZE.y, SIZE.x)
		var over := radius * up.y
		var thin := radius * sin(steep) - (over - radius * cos(steep)) / tan(steep)
		var under := spot + Vector3.UP * (_height(floor_at, spot) - spot.y + radius) - up * over
		var holds := Transform3D(Basis(down, up, down.cross(up)), under + down * (thin + SIZE.x * 0.5) + up * SIZE.y * 0.5)
		var bed := spot - lower * ASIDE_M - along * 0.8
		var bed_up := PlainShapes.normal(floor_at, bed)
		var bed_down := lower.rotated(Vector3.UP, side * 0.9).slide(bed_up).normalized()
		bed.y = _height(floor_at, bed)
		var lies := Transform3D(Basis(bed_down, bed_up, bed_down.cross(bed_up)), bed + bed_up * SIZE.y * 0.5)
		var mesh := PrismMesh.new()
		mesh.size = SIZE
		mesh.left_to_right = 1.0
		var view := PlainShapes.piece(mesh, WOOD, Vector3.ZERO)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(view)
		_wedges.append([view, holds, lies])
	_draw()


func views() -> Array:
	return _wedges.map(func(wedge: Array) -> Node3D: return wedge[0])


# gone: the pipe is not in its bed.
func step(dt: float, gone: bool) -> void:
	if _wedges.is_empty() or _gone == float(gone):
		return
	_gone = move_toward(_gone, float(gone), dt / HOP_S)
	_draw()


func _draw() -> void:
	for wedge: Array in _wedges:
		var holds: Transform3D = wedge[1]
		var lies: Transform3D = wedge[2]
		var turned := Basis(holds.basis.get_rotation_quaternion().slerp(lies.basis.get_rotation_quaternion(), _gone))
		wedge[0].transform = Transform3D(turned * Basis(Vector3.BACK, _gone * TAU),
			holds.origin.lerp(lies.origin, _gone) + Vector3.UP * sin(_gone * PI) * HOP_M)


static func _height(floor_at: Callable, at: Vector3) -> float:
	return float(floor_at.call(at.x, at.z))
