extends RefCounted
# A flat rusted steel washer whose edges are rubbed to bare metal. It lies flat, as a torus does.

const Palette := preload("res://src/core/palette.gd")

const SEGMENTS := 48
const RUST := Color(0.66, 0.4, 0.26)
const BARE := Color(0.58, 0.55, 0.52)


static func build(inner: float, outer: float, thick: float) -> ArrayMesh:
	var h := thick * 0.5
	var chamfer := thick * 0.4
	# The cross-section as radius and height, walked so that each side faces out.
	var section: Array[Vector2] = [
		Vector2(outer - chamfer, h), Vector2(inner + chamfer, h), Vector2(inner, h - chamfer),
		Vector2(inner, chamfer - h), Vector2(inner + chamfer, -h), Vector2(outer - chamfer, -h),
		Vector2(outer, chamfer - h), Vector2(outer, h - chamfer)]
	var rust := StandardMaterial3D.new()
	rust.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	rust.albedo_color = RUST
	rust.metallic = 0.45
	rust.roughness = 0.68
	var bare := StandardMaterial3D.new()
	bare.albedo_color = BARE
	bare.metallic = 0.75
	bare.roughness = 0.45
	var mesh := ArrayMesh.new()
	# The flat faces and the inside of the hole hold the rust; everything that rubs is bare.
	_surface(mesh, section, [0, 2, 4], rust, outer)
	_surface(mesh, section, [1, 3, 5, 6, 7], bare, outer)
	return mesh


static func _surface(mesh: ArrayMesh, section: Array[Vector2], sides: Array, material: Material, outer: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: int in sides:
		var a := section[side]
		var b := section[(side + 1) % section.size()]
		var out := Vector2(b.y - a.y, a.x - b.x).normalized()
		for i in SEGMENTS:
			var from := TAU * i / SEGMENTS
			var to := TAU * (i + 1) / SEGMENTS
			for corner in [[a, from], [a, to], [b, to], [a, from], [b, to], [b, from]]:
				var at: Vector2 = corner[0]
				var angle: float = corner[1]
				var place := Vector3(at.x * cos(angle), at.y, at.x * sin(angle))
				tool.set_normal(Vector3(out.x * cos(angle), out.y, out.x * sin(angle)))
				tool.set_uv(Vector2(place.x, place.z) / outer * 0.7)
				tool.add_vertex(place)
	tool.set_material(material)
	tool.commit(mesh)
