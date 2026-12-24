extends RefCounted

# The drawn steel rope of a cable ride: as thick as an arm, twisted, hanging a little between its two ends. Drawing only,
# the ride keeps its own straight line.

const SHADER := preload("res://src/world/steel_rope.gdshader")
const RADIUS_M := 0.06
const SIDES := 6
const STEP_M := 4.0


# Where the rope is at `u`, 0 at its start and 1 at its end.
static func at(from: Vector3, to: Vector3, sag_m: float, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3.DOWN * sag_m * 4.0 * u * (1.0 - u)


static func build(from: Vector3, to: Vector3, sag_m: float) -> MeshInstance3D:
	var rings := maxi(2, ceili(from.distance_to(to) / STEP_M)) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var faces := PackedInt32Array()
	var along := 0.0
	for r in rings:
		var u := r / float(rings - 1)
		var here := at(from, to, sag_m, u)
		if r > 0:
			along += here.distance_to(at(from, to, sag_m, (r - 1) / float(rings - 1)))
		var way := (at(from, to, sag_m, u + 0.01) - at(from, to, sag_m, u - 0.01)).normalized()
		var side := (way.cross(Vector3.UP) if absf(way.y) < 0.999 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		for s in SIDES + 1:
			var turn := s / float(SIDES)
			var out := side * cos(turn * TAU) + up * sin(turn * TAU)
			points.append(here - from + out * RADIUS_M)
			normals.append(out)
			uvs.append(Vector2(along, turn))
			if r > 0 and s > 0:
				var k := r * (SIDES + 1) + s
				faces.append_array([k - 1, k - SIDES - 1, k, k - 1, k - SIDES - 2, k - SIDES - 1])
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_NORMAL] = normals
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("radius_m", RADIUS_M)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = from
	return view
