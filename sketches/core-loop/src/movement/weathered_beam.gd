extends RefCounted

# A length of old timber or tarred rope between two points, without a body. It opens round the ball like every prop.

const ClearViewProps := preload("res://src/movement/clear_view_props.gd")

const TIMBER := "w2_timber_post"
# Grey old wood. Its grain runs along the picture's width, so a length of it lies along the box's X.
const ASH := "w3_ash_planks"
const ROPE := "w3_tarred_rope"
const TILE_M := 1.4

static var _paints := {}


static func lay(parent: Node3D, from: Vector3, to: Vector3, thick: float, stuff: String, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	var length := from.distance_to(to)
	box.size = Vector3(length, thick, thick) if stuff == ASH else Vector3(thick, thick, length)
	box.material = _paint(stuff, tint)
	part.mesh = box
	parent.add_child(part)
	var way := (to - from).normalized()
	var turn := Basis.looking_at(way, Vector3.BACK if absf(way.y) > 0.9 else Vector3.UP)
	part.transform = Transform3D(turn * Basis(Vector3.UP, PI * 0.5) if stuff == ASH else turn, (from + to) * 0.5)
	return part


static func _paint(stuff: String, tint: Color) -> Material:
	var key := [stuff, tint]
	if not _paints.has(key):
		var paint := StandardMaterial3D.new()
		paint.albedo_color = tint
		paint.albedo_texture = load("res://assets/textures/pbr/%s_albedo.png" % stuff)
		paint.normal_enabled = true
		paint.normal_texture = load("res://assets/textures/pbr/%s_normal.png" % stuff)
		paint.roughness_texture = load("res://assets/textures/pbr/%s_roughness.png" % stuff)
		paint.uv1_triplanar = true
		paint.uv1_scale = Vector3.ONE / TILE_M
		_paints[key] = ClearViewProps.material(paint)
	return _paints[key]


static func reset_for_tests() -> void:
	_paints.clear()
