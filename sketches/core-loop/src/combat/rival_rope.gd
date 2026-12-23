extends MeshInstance3D

# One rope between two points of the world: a straight bar when it is taut, a hanging
# curve when it is slack.

const Palette := preload("res://src/core/palette.gd")

const RADIUS := 0.11
const SIDES := 6
const PARTS := 12

var _mesh := ImmediateMesh.new()


func _init() -> void:
	name = "RivalRope"
	top_level = true
	mesh = _mesh
	material_override = Palette.solid(Palette.CABLE)
	visible = false


func hide_rope() -> void:
	visible = false


func span(from: Vector3, to: Vector3, sag := 0.0) -> void:
	visible = from.distance_to(to) > 0.05
	if not visible:
		return
	global_transform = Transform3D(Basis.IDENTITY, from)
	var parts := 1 if sag <= 0.01 else PARTS
	var line: Array[Vector3] = []
	for i in parts + 1:
		var t := float(i) / parts
		line.append((to - from) * t + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	var side := (to - from).cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var up := side.cross((to - from).normalized())
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in parts:
		for k in SIDES:
			var a := _round(side, up, k)
			var b := _round(side, up, k + 1)
			for corner in [[line[i], a], [line[i + 1], a], [line[i + 1], b], [line[i], a], [line[i + 1], b], [line[i], b]]:
				_mesh.surface_set_normal(corner[1])
				_mesh.surface_add_vertex(corner[0] + corner[1] * RADIUS)
	_mesh.surface_end()


static func _round(side: Vector3, up: Vector3, k: int) -> Vector3:
	var turn := TAU * k / SIDES
	return side * cos(turn) + up * sin(turn)
