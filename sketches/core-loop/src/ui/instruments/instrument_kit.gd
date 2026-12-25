extends RefCounted

# The one box of materials for every sign somebody made and bolted on: lit parts, colours, sizes, and the
# light of the place. Menus, cards and the Camp take theirs from here too.
#
#   InstrumentKit.part(canvas, "gauge_body", rect, lamp)   draws a lit part on a canvas with lit() as material
#   InstrumentKit.flat("key_cap")                          the same part ready lit, for a canvas without it

const PART_SHADER := preload("res://assets/shaders/instrument_part.gdshader")
const SHEEN_SHADER := preload("res://assets/shaders/instrument_sheen.gdshader")
const EYE_SHADER := preload("res://assets/shaders/instrument_eye.gdshader")
const FOLDER := "res://assets/ui/instruments/%s.png"

const TODAY := ""
const DASH := "dash"
const BALL := "ball"
const MAST := "mast"
const BOTH := "both"
const LOOKS := [TODAY, DASH, BALL, BOTH, MAST]
const ARG := "--instruments="

# Who made it says what it is made of. The four makers of drawing 09 share the metals.
const BRASS := Color("c99a52")
const STEEL := Color("a9aaa5")
const COPPER := Color("c27a56")
const ENAMEL_CREAM := Color("e8dcc0")
const ENAMEL_BLACK := Color("22262a")
const ENAMEL_GREEN := Color("1f4a40")
const OXIDE := Color("8b4a37")
const CARD := Color("dcc9a0")
# The inks of makers.gd, so a panel and an instrument are printed in one shop.
const PRINT_DARK := Color("241a14")
const PRINT_CREAM := Color("f3ead3")
# Light from a tube: what works for you. Never amber, that is the goal; never red, that is a blow.
const PHOSPHOR := Color("4dffcf")
const PHOSPHOR_COLD := Color("1d5a4e")

# How much of the speech plate is loudspeaker.
const SPEAKER_W := 108.0
# How much of a tag's height its cut corners and the rivet take at each end, and the room a sign needs beside them.
const TAG_END := 0.36
const TAG_ROOM := 9.0

# Before the first look at the sun.
const LIGHT := {"sun_left": Vector3.ONE * 0.8, "sun_right": Vector3.ONE * 0.1, "open_sky": Vector3.ONE * 0.6, "own_lamp": Vector3.ONE * 0.5}

const VIEW := {"up_view": Vector3.UP, "sun_view": Vector3(0.3, 0.6, 0.7)}

static var look := TODAY
static var _parts := {}
static var _materials: Array[ShaderMaterial] = []
static var _lit: ShaderMaterial
static var _sheen: ShaderMaterial
static var _eye: ShaderMaterial
static var _halo: GradientTexture2D
static var _light := LIGHT.duplicate()
static var _tint := Color.WHITE
static var _view := VIEW.duplicate()


static func on() -> bool:
	return look != TODAY


static func from_args(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with(ARG) and arg.trim_prefix(ARG) in LOOKS:
			return arg.trim_prefix(ARG)
	return TODAY


static func texture(name: String) -> Texture2D:
	if not _parts.has(name):
		_parts[name] = load(FOLDER % name)
	return _parts[name]


static func size_of(name: String) -> Vector2:
	return texture(name).get_size() * 0.5


# `lamp` is how bright the part's own lamp burns, `bright` dims the whole of it.
static func part(canvas: CanvasItem, name: String, rect: Rect2, lamp := 0.0, bright := 1.0, alpha := 1.0) -> void:
	var tex := texture(name)
	var half := tex.get_size() * 0.5
	canvas.draw_texture_rect_region(tex, rect, Rect2(Vector2.ONE * 0.5, half - Vector2.ONE), Color(lamp, bright, 0.0, alpha))


# A part as wide as wanted: its two ends stay whole and the middle is stretched.
static func stretched(canvas: CanvasItem, tex: Texture2D, rect: Rect2, from: Rect2, ends: Vector2, ink := Color.WHITE) -> void:
	var k := rect.size.y / from.size.y
	var l := ends.x * k
	var r := ends.y * k
	canvas.draw_texture_rect_region(tex, Rect2(rect.position, Vector2(l, rect.size.y)), Rect2(from.position, Vector2(ends.x, from.size.y)), ink)
	canvas.draw_texture_rect_region(tex, Rect2(rect.position + Vector2(l, 0.0), Vector2(maxf(0.0, rect.size.x - l - r), rect.size.y)),
		Rect2(from.position + Vector2(ends.x, 0.0), Vector2(from.size.x - ends.x - ends.y, from.size.y)), ink)
	canvas.draw_texture_rect_region(tex, Rect2(Vector2(rect.end.x - r, rect.position.y), Vector2(r, rect.size.y)),
		Rect2(Vector2(from.end.x - ends.y, from.position.y), Vector2(ends.y, from.size.y)), ink)


# A line of speech comes out of a loudspeaker with a plate for its words at `words`. Where a face stands
# before them (`face` wide) the plate runs on behind it.
static func speaker(canvas: CanvasItem, words: Rect2, face := 0.0) -> void:
	var tex := flat("speech_plate")
	var all := tex.get_size()
	var k := words.size.y / all.y
	var plate := words.grow_individual(maxf(face, SPEAKER_W * k), 0.0, 0.0, 0.0)
	stretched(canvas, tex, plate, Rect2(Vector2.ZERO, all), Vector2(SPEAKER_W, 24.0), _tint.lerp(Color.WHITE, 0.35))


# A small stamped tag for a sign that stands by itself. It is read in a hurry, so it is never as dark as its shade.
static func tag(canvas: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	var tex := flat("tag")
	var end := tex.get_height() * TAG_END
	stretched(canvas, tex, rect, Rect2(Vector2.ZERO, tex.get_size()), Vector2(end, end), Color(_tint.lerp(Color.WHITE, 0.45), alpha))


# The slot in a tag that fills with light while a key is held.
static func track(canvas: CanvasItem, rect: Rect2, share: float) -> void:
	canvas.draw_rect(rect.grow(1.5), PRINT_DARK)
	canvas.draw_rect(rect, Color(PHOSPHOR_COLD, 0.55))
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(share, 0.0, 1.0), rect.size.y)), PHOSPHOR)


static func flat(name: String) -> Texture2D:
	return texture(name + "_flat")


# What a cream card looks like in the light of the place, for a part that is drawn ready lit.
static func tint() -> Color:
	return _tint


static func lit() -> ShaderMaterial:
	if _lit == null:
		_lit = _made(PART_SHADER)
	return _lit


static func sheen() -> ShaderMaterial:
	if _sheen == null:
		_sheen = _made(SHEEN_SHADER)
	return _sheen


static func eye() -> ShaderMaterial:
	if _eye == null:
		_eye = ShaderMaterial.new()
		_eye.shader = EYE_SHADER
	return _eye


static func halo() -> Texture2D:
	if _halo == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.0)])
		_halo = GradientTexture2D.new()
		_halo.gradient = g
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1.0, 0.5)
		_halo.width = 96
		_halo.height = 96
	return _halo


# A material of its own that still gets the light of the place.
static func follow_light(mat: ShaderMaterial) -> void:
	_materials.append(mat)
	for key: String in _light:
		mat.set_shader_parameter(key, _light[key])
	for key: String in _view:
		mat.set_shader_parameter(key, _view[key])


static func forget(mat: ShaderMaterial) -> void:
	_materials.erase(mat)


# `side` is where the sun stands across the picture, -1 left to 1 right; `reach` how much of it arrives here.
static func set_light(sun: Color, side: float, reach: float, sky: Color) -> void:
	var right := smoothstep(-0.8, 0.8, side)
	var s := Vector3(sun.r, sun.g, sun.b) * reach
	var a := Vector3(sky.r, sky.g, sky.b)
	var night := 1.0 - clampf(reach * sun.get_luminance() + sky.get_luminance() * 0.7, 0.0, 1.0)
	var next := {"sun_left": s * (1.0 - right * 0.92), "sun_right": s * (0.08 + right * 0.92), "open_sky": a, "own_lamp": Vector3.ONE * lerpf(0.35, 1.0, night)}
	var moved := false
	for key: String in next:
		moved = moved or not (next[key] as Vector3).is_equal_approx(_light[key])
	if not moved:
		return
	_light = next
	var white := (s * 0.55 + a * 0.62).clamp(Vector3.ONE * 0.10, Vector3.ONE)
	_tint = Color(pow(white.x, 1.0 / 2.2), pow(white.y, 1.0 / 2.2), pow(white.z, 1.0 / 2.2))
	for mat in _materials:
		for key: String in _light:
			mat.set_shader_parameter(key, _light[key])


# What the glass mirrors: which way is up and where the sun stands, as the camera sees it.
static func set_view(up: Vector3, sun: Vector3) -> void:
	var next := {"up_view": up.snappedf(0.01), "sun_view": sun.snappedf(0.01)}
	if next == _view:
		return
	_view = next
	for mat in _materials:
		for key: String in _view:
			mat.set_shader_parameter(key, _view[key])


# Glass over an instrument, on a canvas with sheen(): a dome or an upright tube, `wide` is its radius in its picture.
static func glass(canvas: CanvasItem, name: String, rect: Rect2, bright: float, alpha: float, upright: bool) -> void:
	var tex := texture(name)
	var half := tex.get_size() * 0.5
	canvas.draw_texture_rect_region(tex, rect, Rect2(Vector2.ONE * 0.5, half - Vector2.ONE), Color(0.0, bright, 1.0 if upright else 0.5, alpha))


static func _made(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	follow_light(mat)
	return mat


static func reset_for_tests() -> void:
	look = TODAY
	_light = LIGHT.duplicate()
	_view = VIEW.duplicate()
	_tint = Color.WHITE
	_parts.clear()
	_materials.clear()
	_lit = null
	_sheen = null
	_eye = null
	_halo = null
