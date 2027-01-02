extends Node3D
# Ground made of heights, 801 x 801 of them and 2 m apart, laid as square tiles: each is one picture and one solid.
# Reading a file and making a tile touch no node, so another thread may do them; only `lay` belongs to the scene.

const N := 801
const STEP := 2.0
const HALF := 800.0
const TILE := 80
const TILE_M := TILE * STEP

var land := PackedFloat32Array()
var _views: Array[MeshInstance3D] = []


func height(x: float, z: float) -> float:
	var i := clampf((x + HALF) / STEP, 0.0, N - 1.001)
	var j := clampf((z + HALF) / STEP, 0.0, N - 1.001)
	var a := int(i)
	var b := int(j)
	return lerpf(lerpf(land[b * N + a], land[b * N + a + 1], i - a), lerpf(land[(b + 1) * N + a], land[(b + 1) * N + a + 1], i - a), j - b)


# ".heights" is packed: centimetres, kept as the change of the change from one point to the next, low bytes first, then
# high bytes. ".f32" is plain floats.
static func read(path: String) -> PackedFloat32Array:
	var file := FileAccess.get_file_as_bytes(path)
	if path.get_extension() == "f32":
		return file.to_float32_array()
	var count := N * N
	var raw := file.decompress(count * 2, FileAccess.COMPRESSION_DEFLATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var above := PackedInt32Array()
	above.resize(N)
	for j in N:
		var here := 0
		for i in N:
			var k := j * N + i
			var step := raw[k] | (raw[count + k] << 8)
			above[i] += step - 65536 if step > 32767 else step
			here += above[i]
			out[k] = here * 0.01
	return out


# The corners of the tiles that cover `area`, in metres.
static func tiles(area: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in range(0, N - 1, TILE):
		for x in range(0, N - 1, TILE):
			if area.intersects(Rect2(x * STEP - HALF, z * STEP - HALF, TILE_M, TILE_M)):
				out.append(Vector2i(x, z))
	return out


static func make(from: PackedFloat32Array, corner: Vector2i) -> Dictionary:
	var side := TILE + 1
	var heights := PackedFloat32Array()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	heights.resize(side * side)
	points.resize(side * side)
	normals.resize(side * side)
	for j in side:
		var row := (corner.y + j) * N
		var up := maxi(corner.y + j - 1, 0) * N
		var down := mini(corner.y + j + 1, N - 1) * N
		for i in side:
			var x := corner.x + i
			var k := j * side + i
			heights[k] = from[row + x]
			points[k] = Vector3(x * STEP - HALF, heights[k], (corner.y + j) * STEP - HALF)
			normals[k] = Vector3(from[row + maxi(x - 1, 0)] - from[row + mini(x + 1, N - 1)], 2.0 * STEP, from[up + x] - from[down + x]).normalized()
	return {"corner": corner, "heights": heights, "points": points, "normals": normals, "corners": _corners()}


func lay(made: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made.points
	arrays[Mesh.ARRAY_NORMAL] = made.normals
	arrays[Mesh.ARRAY_INDEX] = made.corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = _clay()
	_views.append(view)
	add_child(view)
	var shape := HeightMapShape3D.new()
	shape.map_width = TILE + 1
	shape.map_depth = TILE + 1
	shape.map_data = made.heights
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.scale = Vector3(STEP, 1.0, STEP)
	holder.position = Vector3((made.corner.x + TILE * 0.5) * STEP - HALF, 0, (made.corner.y + TILE * 0.5) * STEP - HALF)
	var body := StaticBody3D.new()
	body.add_child(holder)
	add_child(body)


# A place dresses its own ground. Without that it is bare clay.
func dress(look: Material) -> void:
	for view in _views:
		view.material_override = look


static func _corners() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(TILE * TILE * 6)
	var k := 0
	for j in TILE:
		for i in TILE:
			var a := j * (TILE + 1) + i
			for corner: int in [a, a + 1, a + TILE + 1, a + 1, a + TILE + 2, a + TILE + 1]:
				out[k] = corner
				k += 1
	return out


# Flat ground pale, steep ground dark, one fine line every 10 m of height.
static func _clay() -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = "shader_type spatial;\nvarying vec3 w;\nvarying float up;\nvoid vertex() { w = VERTEX; up = NORMAL.y; }\nvoid fragment() {\n\tvec2 c = floor(w.xz / 5.0);\n\tfloat k = mod(c.x + c.y, 2.0);\n\tvec3 flat_look = mix(vec3(0.42, 0.41, 0.40), vec3(0.48, 0.47, 0.45), k);\n\tvec3 steep = vec3(0.20, 0.15, 0.13);\n\tALBEDO = mix(steep, flat_look, smoothstep(0.80, 0.95, up));\n\tfloat l = abs(fract(w.y / 10.0 - 0.5) - 0.5) / max(fwidth(w.y / 10.0), 0.0001);\n\tALBEDO *= mix(0.6, 1.0, clamp(l, 0.0, 1.0));\n\tROUGHNESS = 0.9;\n}"
	return look
