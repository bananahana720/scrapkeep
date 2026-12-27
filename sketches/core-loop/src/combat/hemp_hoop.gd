extends MeshInstance3D

# A hoop of three twisted strands, as the great ropes are laid, with their fibres and their tar. It lies about its own z.

const Paint := preload("res://assets/shaders/island_hoop.gdshader")
const Rope := preload("res://src/combat/island_rope.gd")
# The great rope's own build, in metres: from its middle to a strand's middle, a strand's half thickness, one turn of the
# lay and one picture of the fibres. A hoop has the same in small.
const ORBIT_M := 6.0
const STRAND_M := 5.2
const LAY_M := 58.0
const TILE_M := 16.4
const STRANDS := 3
const SIDES := 8
const ROWS_IN_A_LAY := 12
const TARRED_PLACES := 6


func build(radius: float, thick: float) -> void:
	mesh = _strands(radius, thick)
	var paint := ShaderMaterial.new()
	paint.shader = Paint
	for row: Array in [["hemp", "albedo"], ["relief", "normal"], ["grain", "roughness"]]:
		paint.set_shader_parameter(row[0], load(Rope.HEMP % row[1]))
	material_override = paint


# Whole turns of the lay and whole pictures of the fibres go round it, so it has no seam.
static func _strands(radius: float, thick: float) -> ArrayMesh:
	var small := thick / (ORBIT_M + STRAND_M)
	var lays := roundi(TAU * radius / (LAY_M * small))
	var tiles := roundi(TAU * radius / (TILE_M * small))
	var rows := lays * ROWS_IN_A_LAY
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var fibres := PackedVector2Array()
	var places := PackedVector2Array()
	var faces := PackedInt32Array()
	for k in STRANDS:
		var first := points.size()
		for r in rows + 1:
			var share := float(r) / rows
			var out := Vector3(cos(TAU * share), sin(TAU * share), 0.0)
			var lay := TAU * (float(k) / STRANDS + lays * share)
			var middle := out * radius + (out * cos(lay) + Vector3.BACK * sin(lay)) * ORBIT_M * small
			for i in SIDES + 1:
				var turn := TAU * i / SIDES
				var normal := out * cos(turn) + Vector3.BACK * sin(turn)
				var tangent := Vector3.BACK * cos(turn) - out * sin(turn)
				points.append(middle + normal * STRAND_M * small)
				normals.append(normal)
				tangents.append_array([tangent.x, tangent.y, tangent.z, -1.0])
				fibres.append(Vector2(2.0 * i / SIDES, tiles * share))
				places.append(Vector2(TARRED_PLACES * share, 0.0))
		for r in rows:
			for i in SIDES:
				var a := first + r * (SIDES + 1) + i
				var b := a + SIDES + 1
				faces.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = fibres
	arrays[Mesh.ARRAY_TEX_UV2] = places
	arrays[Mesh.ARRAY_INDEX] = faces
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out_mesh
