extends RefCounted

# Numbers painted by hand on what somebody holds up, read from the -Z side.

const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const PAINT_M := 0.34
const DOT_M := 0.17
const DOT_APART_M := 0.42
const DOTS_LOW_M := -1.5
# Brush strokes, each a line of points in a field 1 wide and 1.7 high around the middle.
const STROKES := {
	"0": [[[0.0, 0.85], [-0.42, 0.6], [-0.5, 0.0], [-0.42, -0.6], [0.0, -0.85], [0.42, -0.6], [0.5, 0.0], [0.42, 0.6], [0.0, 0.85]]],
	"1": [[[-0.3, 0.5], [0.08, 0.85], [0.05, -0.85]]],
	"2": [[[-0.46, 0.5], [-0.2, 0.83], [0.25, 0.8], [0.46, 0.45], [0.3, 0.05], [-0.5, -0.8]], [[-0.5, -0.8], [0.52, -0.78]]],
	"3": [[[-0.44, 0.65], [0.0, 0.86], [0.42, 0.6], [0.32, 0.2], [-0.08, 0.05], [0.38, -0.12], [0.47, -0.5], [0.05, -0.86], [-0.48, -0.65]]],
	"4": [[[0.12, 0.86], [-0.52, -0.22], [0.56, -0.2]], [[0.24, 0.3], [0.22, -0.86]]],
	"5": [[[0.46, 0.8], [-0.36, 0.82], [-0.42, 0.12], [0.1, 0.2], [0.47, -0.14], [0.42, -0.6], [0.0, -0.86], [-0.48, -0.66]]],
	"6": [[[0.36, 0.8], [-0.2, 0.5], [-0.48, -0.15], [-0.36, -0.7], [0.05, -0.86], [0.45, -0.55], [0.38, -0.08], [-0.02, 0.06], [-0.44, -0.22]]],
	"7": [[[-0.48, 0.8], [0.5, 0.8], [-0.1, -0.86]]],
	"8": [[[0.02, 0.05], [-0.38, 0.38], [-0.24, 0.8], [0.22, 0.82], [0.38, 0.42], [0.02, 0.05], [-0.46, -0.36], [-0.28, -0.82], [0.26, -0.84], [0.47, -0.38], [0.02, 0.05]]],
	"9": [[[0.42, 0.3], [0.05, -0.06], [-0.4, 0.14], [-0.42, 0.6], [-0.05, 0.86], [0.36, 0.68], [0.44, 0.2], [0.22, -0.86]]],
}


# The number as somebody paints it with a broad brush, on the side the ball comes from.
static func view(number: String, colour: Color) -> MeshInstance3D:
	var painted := PlainShapes.piece(mesh(number), colour, Vector3(0.0, 0.0, -0.095))
	# A copy: pieces of one colour share their surface.
	var paint := painted.material_override.duplicate() as StandardMaterial3D
	paint.metallic = 0.0
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	painted.material_override = paint
	return painted


# dots: as many of them in a row under it, for whoever counts faster than they read.
static func mesh(number: String, dots := 0) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.FORWARD)
	var size := 1.25 if number.length() == 1 else 0.95
	for place in number.length():
		var middle := (place - (number.length() - 1) * 0.5) * 1.15
		for stroke: Array in STROKES[number[place]]:
			for i in range(1, stroke.size()):
				_dab(tool, _at(stroke[i - 1], middle, size), _at(stroke[i], middle, size), PAINT_M * (0.5 + 0.06 * sin(i * 2.7 + place)))
	for i in dots:
		_dot(tool, Vector2((i - (dots - 1) * 0.5) * DOT_APART_M, DOTS_LOW_M), DOT_M)
	return tool.commit()


# Mirrored, because it is read from the -Z side.
static func _at(point: Array, middle: float, size: float) -> Vector2:
	return Vector2(-(float(point[0]) + middle), float(point[1])) * size


static func _dab(tool: SurfaceTool, from: Vector2, to: Vector2, half: float) -> void:
	var across := (to - from).normalized().orthogonal() * half
	for corner: Vector2 in [from + across, to + across, to - across, from + across, to - across, from - across]:
		tool.add_vertex(Vector3(corner.x, corner.y, 0.0))
	for end: Vector2 in [from, to]:
		_dot(tool, end, half)


static func _dot(tool: SurfaceTool, at: Vector2, radius: float) -> void:
	for k in 10:
		for corner: Vector2 in [at, at + Vector2.from_angle(TAU * k / 10.0) * radius, at + Vector2.from_angle(TAU * (k + 1) / 10.0) * radius]:
			tool.add_vertex(Vector3(corner.x, corner.y, 0.0))
