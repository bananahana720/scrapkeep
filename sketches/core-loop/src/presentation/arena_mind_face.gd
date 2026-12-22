extends RefCounted

# The floor of the Mind's arena is the face of its clock: twelve enamel plates, a ring of sixty minutes, twelve hours in
# iron bars, and the lane the machine has worn into it. Paint and shapes only; nothing here is solid.
# The hours stand with their heads to the hub, so whoever rolls in from the rim reads them upright, and they are drawn
# tall because a ball's eye sees the floor at a low angle.

const Finishes := preload("res://src/presentation/highdraft_finishes.gd")
const Craft := preload("res://src/presentation/world23_chunk_craft.gd")
const Palette := preload("res://src/core/palette.gd")

const TONE := "res://assets/textures/pbr/w3_cast_bronze_albedo.png"
const LIFT := 0.035
const HOURS := ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
const TWELVE_AT := PI * 0.5
const HOUR_IN := 23.5
const HOUR_OUT := 28.7
const THICK := 0.95
const THIN := 0.5
const SERIF := 0.42
const GAP := 0.62
const MINUTES := 60
const MINUTE_IN := 31.0
const MINUTE_OUT := 33.0
const MINUTE_WIDE := 0.3
const FIVE_WIDE := 0.95
const RINGS := [6.5, 13.5, 22.0, 30.0, 34.2]
const RING_WIDE := 0.7
const LEAVES := 4
const LEAF_IN := 13.0
const LEAF_OUT := 21.0
const LEAF_HALF := 3.2
const LEAF_LINE := 0.2
const BONE := Color("beb196")
const IRON := Color("20262a")
const COPPER := Color("84603e")
const ENAMEL := Color("3b5962")
const CHAPTER := Color("2c444c")
const BARE := Color("7d7a74")
const RUST := Color("5b3a28")

var _iron := _Sheet.new()
var _paint := _Sheet.new()


class _Sheet:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func lay(mesh: ArrayMesh, material: Material) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func floor_material() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = preload("res://src/presentation/arena_mind_face.gdshader")
	out.set_shader_parameter("tex_tone", load(TONE))
	out.set_shader_parameter("tex_grain", Palette.painted_texture(256))
	out.set_shader_parameter("enamel", ENAMEL)
	out.set_shader_parameter("chapter", CHAPTER)
	out.set_shader_parameter("bare", BARE)
	out.set_shader_parameter("rust", RUST)
	return out


static func marks() -> ArrayMesh:
	return new()._marks()


func _marks() -> ArrayMesh:
	for r: float in RINGS:
		_ring(r, RING_WIDE, COPPER if r == RINGS[2] or r == RINGS[-1] else IRON)
	for k in MINUTES:
		var five := k % 5 == 0
		var dir := _way(TAU * k / MINUTES)
		_bar(dir * MINUTE_IN, dir * MINUTE_OUT, FIVE_WIDE if five else MINUTE_WIDE, COPPER if five else BONE)
	for k in HOURS.size():
		_hour(HOURS[k], _way(TAU * k / HOURS.size()))
	for k in LEAVES:
		_leaf(Vector2.RIGHT.rotated(TAU * (k + 0.5) / LEAVES))
	var mesh := ArrayMesh.new()
	_iron.lay(mesh, _marks_material("inlay", 0.5))
	_paint.lay(mesh, _marks_material("paint", 0.0))
	return mesh


static func _marks_material(label: String, metal: float) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.resource_name = label
	out.vertex_color_use_as_albedo = true
	out.vertex_color_is_srgb = true
	out.roughness = 0.5
	out.metallic = metal
	out.metallic_specular = 0.6
	Craft.enrich_standard_pbr(out, 0.14, 0.25)
	# Paint lies flat: a bump in it would break the numerals up at the ball's low angle.
	out.normal_enabled = metal > 0.0
	return out


# Clockwise seen from above, twelve on the side the ball comes in from.
static func _way(turn: float) -> Vector2:
	return Vector2.RIGHT.rotated(TWELVE_AT + turn)


# `x` runs along the word as its reader sees it, `y` from its foot at the rim to its head at the hub, 0 to 1.
func _hour(word: String, dir: Vector2) -> void:
	var wide := -GAP
	for letter in word:
		wide += _width(letter) + GAP
	var x := -wide * 0.5
	for letter in word:
		_letter(letter, x, dir)
		x += _width(letter) + GAP


static func _width(letter: String) -> float:
	return THICK if letter == "I" else 2.9


func _letter(letter: String, x: float, dir: Vector2) -> void:
	var w := _width(letter)
	match letter:
		"I":
			_stroke(x + w * 0.5, 1.0, x + w * 0.5, 0.0, THICK, dir)
			_serif(x + w * 0.5, 1.0, dir)
			_serif(x + w * 0.5, 0.0, dir)
		"V":
			_stroke(x + 0.45, 1.0, x + w * 0.5, 0.02, THICK, dir)
			_stroke(x + w - 0.25, 1.0, x + w * 0.5, 0.02, THIN, dir)
			_serif(x + 0.45, 1.0, dir)
			_serif(x + w - 0.25, 1.0, dir)
		"X":
			_stroke(x + 0.45, 1.0, x + w - 0.45, 0.0, THICK, dir)
			_stroke(x + w - 0.3, 1.0, x + 0.3, 0.0, THIN, dir)
			for foot in [0.0, 1.0]:
				_serif(x + 0.45, foot, dir)
				_serif(x + w - 0.45, foot, dir)


func _stroke(x0: float, y0: float, x1: float, y1: float, width: float, dir: Vector2) -> void:
	_bar(_at(x0, y0, dir), _at(x1, y1, dir), width, BONE)


func _serif(x: float, y: float, dir: Vector2) -> void:
	_bar(_at(x - THICK * 0.8, y, dir), _at(x + THICK * 0.8, y, dir), SERIF, BONE)


static func _at(x: float, y: float, dir: Vector2) -> Vector2:
	return dir * lerpf(HOUR_OUT, HOUR_IN, y) + Vector2(dir.y, -dir.x) * x


# The seam a ramp folds up out of, with its hinge at the rim side.
func _leaf(dir: Vector2) -> void:
	var side := dir.orthogonal() * LEAF_HALF
	for edge in [[-side, side, LEAF_OUT, LEAF_OUT], [-side, side, LEAF_IN, LEAF_IN], [side, side, LEAF_IN, LEAF_OUT], [-side, -side, LEAF_IN, LEAF_OUT]]:
		_bar(dir * edge[2] + edge[0], dir * edge[3] + edge[1], LEAF_LINE, IRON)
	for k in 3:
		var at := dir * LEAF_OUT + side * (k - 1) * 0.72
		_bar(at - side * 0.14, at + side * 0.14, LEAF_LINE * 3.2, COPPER)


func _ring(r: float, width: float, colour: Color) -> void:
	var steps := int(ceil(TAU * r / 2.0))
	for k in steps:
		var a := Vector2.RIGHT.rotated(TAU * k / steps)
		var b := Vector2.RIGHT.rotated(TAU * (k + 1) / steps)
		_quad(a * (r - width * 0.5), b * (r - width * 0.5), b * (r + width * 0.5), a * (r + width * 0.5), colour)


func _bar(a: Vector2, b: Vector2, width: float, colour: Color) -> void:
	var side := (b - a).orthogonal().normalized() * width * 0.5
	_quad(a - side, b - side, b + side, a + side, colour)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, colour: Color) -> void:
	var sheet := _paint if colour == BONE else _iron
	var faces_up := (b - a).cross(c - a) > 0.0
	for p: Vector2 in [a, b, c, a, c, d] if faces_up else [a, c, b, a, d, c]:
		sheet.points.append(Vector3(p.x, LIFT, p.y))
		sheet.normals.append(Vector3.UP)
		sheet.colors.append(colour)
