extends RefCounted

# The runaway wheel, drawn as one mesh of plain triangles. It stands on the ground, its axle along x, and rolls along z.
# Seen from the front it is a narrow post with a saw's edge. Seen from the side it is a wide round target with a hub.
# UV.x names the stuff of each part for the shader in wheel_view.gd.

# danger: the toothed rim is what hits the ball.
const RADIUS := 1.5
const THICK := 0.8
const TEETH := 14
const ROOT := 1.2
const INNER := 0.98
const HUB := 0.5
const HUB_THICK := 1.15
const SPOKES := 5
const SPOKE_WIDE := 0.13
# The two lugs, half a turn apart. One strikes the ground on each beat.
const LUG := 0.17
const LUG_WIDE := 0.17
const RIM := 0.0
const HUB_PAINT := 1.0
const IRON := 2.0
const AXLE := 3.0
const AXLE_R := 0.1


static func build() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rim(st)
	for i in SPOKES:
		var at := TAU * i / SPOKES
		_bar(st, at, HUB * 0.8, INNER + 0.05, SPOKE_WIDE, THICK * 0.22, IRON)
	for i in 2:
		_bar(st, PI * i, ROOT - 0.04, RADIUS + LUG, LUG_WIDE, THICK * 0.62, RIM)
	_drum(st, HUB, HUB_THICK * 0.5, 16)
	return st.commit()


# A bar from the middle of one wheel to the middle of the one beside it, `long` metres away along x.
static func axle(long: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU * i / 8
		var b := TAU * (i + 1) / 8
		_quad(st, [_on(a, AXLE_R, 0.0), _on(b, AXLE_R, 0.0), _on(b, AXLE_R, long), _on(a, AXLE_R, long)], _on((a + b) * 0.5, 1.0, 0.0), AXLE)
	return st.commit()


static func _on(angle: float, r: float, x: float) -> Vector3:
	return Vector3(x, sin(angle) * r, cos(angle) * r)


# A saw's rim: each tooth leans, so which way it rolls shows in its outline.
static func _rim(st: SurfaceTool) -> void:
	var half := THICK * 0.5
	for i in TEETH:
		var a := TAU * i / TEETH
		var tip := TAU * (i + 0.72) / TEETH
		var b := TAU * (i + 1) / TEETH
		for side: float in [-1.0, 1.0]:
			var x := half * side
			var out := Vector3.RIGHT * side
			_tri(st, [_on(a, INNER, x), _on(a, ROOT, x), _on(tip, RADIUS, x)], out, RIM)
			_tri(st, [_on(a, INNER, x), _on(tip, RADIUS, x), _on(b, INNER, x)], out, RIM)
			_tri(st, [_on(b, INNER, x), _on(tip, RADIUS, x), _on(b, ROOT, x)], out, RIM)
		for step: Array in [[a, ROOT, tip, RADIUS, 1.0], [tip, RADIUS, b, ROOT, 1.0], [a, INNER, b, INNER, -1.0]]:
			var mid: float = (step[0] + step[2]) * 0.5
			_quad(st, [_on(step[0], step[1], -half), _on(step[2], step[3], -half), _on(step[2], step[3], half), _on(step[0], step[1], half)],
				_on(mid, 1.0, 0.0) * float(step[4]), RIM)


static func _bar(st: SurfaceTool, angle: float, from: float, to: float, wide: float, half: float, paint: float) -> void:
	var along := _on(angle, 1.0, 0.0)
	var across := _on(angle + PI * 0.5, wide * 0.5, 0.0)
	var x := Vector3.RIGHT * half
	var near := along * from
	var far := along * to
	for side: float in [-1.0, 1.0]:
		_quad(st, [near - across + x * side, far - across + x * side, far + across + x * side, near + across + x * side], Vector3.RIGHT * side, paint)
		_quad(st, [near + across * side - x, far + across * side - x, far + across * side + x, near + across * side + x], across.normalized() * side, paint)
	_quad(st, [far - across - x, far + across - x, far + across + x, far - across + x], along, paint)


static func _drum(st: SurfaceTool, r: float, half: float, sides: int) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		_quad(st, [_on(a, r, -half), _on(b, r, -half), _on(b, r, half), _on(a, r, half)], _on((a + b) * 0.5, 1.0, 0.0), HUB_PAINT)
		for side: float in [-1.0, 1.0]:
			_tri(st, [Vector3(half * side, 0, 0), _on(a, r, half * side), _on(b, r, half * side)], Vector3.RIGHT * side, HUB_PAINT)


static func _quad(st: SurfaceTool, p: Array, out: Vector3, paint: float) -> void:
	_tri(st, [p[0], p[1], p[2]], out, paint)
	_tri(st, [p[0], p[2], p[3]], out, paint)


# Godot's front faces turn clockwise.
static func _tri(st: SurfaceTool, p: Array, out: Vector3, paint: float) -> void:
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var c: Vector3 = p[2]
	var order := [a, c, b] if (b - a).cross(c - a).dot(out) > 0.0 else [a, b, c]
	for point: Vector3 in order:
		st.set_uv(Vector2(paint, 0.0))
		st.set_normal(out.normalized())
		st.add_vertex(point)
