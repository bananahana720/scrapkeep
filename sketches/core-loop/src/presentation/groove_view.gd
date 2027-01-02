extends Node3D
# The laid bed under the great ball's round. The ground has the groove's shape and carries everybody. This is only its skin, a
# hand's width over it, in pieces so that what is out of sight is not drawn.

const GreatPath := preload("res://src/world/great_path.gd")
const LOOK: Shader = preload("res://assets/shaders/groove.gdshader")

const HALF_M := 11.0
const ACROSS := 14
const EVERY_M := 3.0
const PIECE_M := 96.0
const OVER_M := 0.08
const SIDING_M := 0.02
const SEEN_M := 900.0

var _look := ShaderMaterial.new()


# `closed` for a round. A siding ends where it comes to one, and lies a finger's breadth over its bed.
func lay(path: GreatPath, height: Callable, closed := true) -> void:
	_look.shader = LOOK
	var count := ceili(path.lap_m() / PIECE_M)
	for i in count:
		var from := path.lap_m() * i / count
		var view := MeshInstance3D.new()
		view.mesh = _piece(path, height, from, path.lap_m() * (i + 1) / count, closed)
		view.material_override = _look
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = SEEN_M
		if not closed:
			view.position.y = SIDING_M
		add_child(view)


# Across the way at `metre`. Its corners are cut so that two pieces of a bend meet without a gap.
static func _across(path: GreatPath, metre: float, closed: bool) -> Vector3:
	var lap := path.lap_m()
	var before: Vector3 = path.along(fposmod(metre - EVERY_M, lap) if closed else metre - EVERY_M).way
	var after: Vector3 = path.along(fposmod(metre + EVERY_M, lap) if closed else metre + EVERY_M).way
	return (before + after).cross(Vector3.UP).normalized()


static func _piece(path: GreatPath, height: Callable, from: float, to: float, closed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := ceili((to - from) / EVERY_M)
	for j in rows + 1:
		var metre := lerpf(from, to, float(j) / rows)
		var middle: Vector3 = path.along(metre).at
		var across := _across(path, metre, closed)
		for i in ACROSS + 1:
			var off := HALF_M * (2.0 * i / ACROSS - 1.0)
			var spot := middle + across * off
			var ground: float = height.call(spot.x, spot.z)
			spot.y = ground + OVER_M
			st.set_uv(Vector2(off, metre))
			st.add_vertex(spot)
	for j in rows:
		for i in ACROSS:
			var a := j * (ACROSS + 1) + i
			for corner: int in [a, a + ACROSS + 1, a + 1, a + 1, a + ACROSS + 1, a + ACROSS + 2]:
				st.add_index(corner)
	st.generate_normals()
	return st.commit()
