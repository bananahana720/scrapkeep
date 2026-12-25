extends RefCounted

# What the four makers build their signs from: the lit pieces tools/makers/bake_pieces.py renders, their type
# and their inks. Every panel outside the rolling display is put together here, so a sign tells who made it.
#   workshop  rubbed card, wood type, one spot ink   shop     riveted blued steel, brass tag
#   company   green enamel under glass, dead true   camp     split flaps, punched time cards

const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const AppShell := preload("res://src/core/app_shell.gd")

const DIR := "res://assets/ui/makers/"
const PARTS_DIR := "res://assets/ui/parts/"
# How many picture pixels one panel pixel has, and the room round a piece for its shadow (panel pixels).
const SCALE := 2.0
const PAD := 24.0
# Corners that keep their size when a piece is stretched, in panel pixels from the piece's own edge.
const PIECES := {
	"case": {"corner": 38.0, "pad": PAD}, "well": {"corner": 14.0, "pad": 0.0},
	"poster": {"corner": 60.0, "pad": PAD}, "note": {"corner": 40.0, "pad": PAD},
	"timecard": {"corner": 44.0, "pad": PAD}, "pocket": {"corner": 32.0, "pad": PAD},
	"ledger": {"corner": 38.0, "pad": PAD}, "tag": {"corner": 24.0, "pad": PAD},
	"glass": {"corner": 34.0, "pad": PAD}, "plate": {"corner": 26.0, "pad": PAD},
	"switch": {"corner": 26.0, "pad": PAD}, "board": {"corner": 40.0, "pad": PAD},
	"arrow": {"corner": 0.0, "pad": PAD}, "name": {"corner": 0.0, "pad": PAD}, "post": {"corner": 0.0, "pad": 0.0},
	"plate_b": {"corner": 26.0, "pad": PAD}, "plate_c": {"corner": 26.0, "pad": PAD},
	"lamp": {"corner": 0.0, "pad": PAD}, "shade": {"corner": 0.0, "pad": PAD},
	"clip": {"corner": 0.0, "pad": PAD}, "nail": {"corner": 0.0, "pad": PAD},
}

# 720 lines show 0.8 of a panel pixel, so 19 here is the 15 px that a caption never goes below.
const CAPTION := 19
const WORDS := 23
const NAME := 40
const NUMBER := 84

const PRINT := Color("241a14")
const PRINT_SOFT := Color("4a382a")
# Stamp pads and grease pencils. Red stands for danger alone, amber for the goal.
const STAMP := Color("37306b")
# The same stamp where it lands on dark steel.
const STAMP_PAINT := Color("d9d3f2")
const PENCIL := Color("2b2f52")
# A poster's one spot ink says what the part belongs to, and so does the shape that is printed in it.
const FAMILIES := {
	"weapon": {"ink": Color("2c4488"), "shape": "square"},
	"movement": {"ink": Color("3c6b2c"), "shape": "arrow"},
	"special": {"ink": Color("6b3276"), "shape": "diamond"},
	"smash": {"ink": Color("6d431d"), "shape": "hexagon"},
	"line": {"ink": Color("44525f"), "shape": "circle"},
}
const FLAP_INK := Color("f3ead3")
const LAMP := Color("ffb347")
const FOCUS := Color("fff3d6")

const STENCIL_PATH := "res://assets/fonts/ArchivoBlack-Regular.ttf"
const COMPANY_PATH := "res://assets/fonts/IBMPlexSans-SemiBold.ttf"

const INK_SHADER := preload("res://assets/ui/makers/ink.gdshader")

# Which drawing of a panel stands: "" is the old one. Set by --makers-title= and --makers-cards= for comparing.
static var title := "post"
static var cards := "poster"
static var pages := "made"

static var _pictures := {}
static var _parts := {}
static var _inks := {}


static func read_flags() -> void:
	title = AppShell.flag_value("--makers-title=", title)
	cards = AppShell.flag_value("--makers-cards=", cards)
	pages = AppShell.flag_value("--makers-pages=", pages)


static func reset_for_tests() -> void:
	_pictures.clear()
	_parts.clear()
	_inks.clear()
	title = "post"
	cards = "poster"
	pages = "made"


static func poster_face() -> Font:
	return UiFonts.face_at(STENCIL_PATH)


static func company_face() -> Font:
	return UiFonts.face_at(COMPANY_PATH)


static func picture(piece: String) -> Texture2D:
	if not _pictures.has(piece):
		var path := DIR + piece + ".webp"
		_pictures[piece] = load(path) if ResourceLoader.exists(path) else null
	return _pictures[piece]


# The real part a card is about, rendered from the game's own model, or null when it has none yet.
static func part(id: String) -> Texture2D:
	if not _parts.has(id):
		var path := PARTS_DIR + id + ".png"
		_parts[id] = load(path) if ResourceLoader.exists(path) else null
	return _parts[id]


# A piece with its body on `rect`; its shadow falls outside. Corners keep their size.
static func draw(canvas: CanvasItem, piece: String, rect: Rect2, light := Color.WHITE) -> void:
	var tex := picture(piece)
	if tex == null:
		canvas.draw_rect(rect, Color(PRINT, light.a))
		return
	var row: Dictionary = PIECES[piece]
	var pad: float = row.pad
	var corner: float = row.corner
	if corner <= 0.0:
		var body := tex.get_size() / SCALE - Vector2.ONE * pad * 2.0
		canvas.draw_texture_rect(tex, rect.grow_individual(pad * rect.size.x / body.x, pad * rect.size.y / body.y, pad * rect.size.x / body.x, pad * rect.size.y / body.y), false, light)
		return
	var edge := (corner + pad)
	var outer := rect.grow(pad)
	# A small panel gets smaller rivets rather than overlapping ones.
	var fit := minf(1.0, minf(outer.size.x, outer.size.y) / (edge * 2.0))
	if fit < 1.0:
		outer = rect.grow(pad * fit)
	var src := edge * SCALE
	var size := tex.get_size()
	var xs := [outer.position.x, outer.position.x + edge * fit, outer.end.x - edge * fit, outer.end.x]
	var ys := [outer.position.y, outer.position.y + edge * fit, outer.end.y - edge * fit, outer.end.y]
	var us := [0.0, src, size.x - src, size.x]
	var vs := [0.0, src, size.y - src, size.y]
	for i in 3:
		for j in 3:
			var to := Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if to.size.x > 0.01 and to.size.y > 0.01:
				canvas.draw_texture_rect_region(tex, to, Rect2(us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j]), light)


# The same piece as a style box: the picture that comes at one to one, its shadow outside the box.
static func dress_box(box: StyleBoxTexture, piece: String) -> bool:
	var tex := picture(piece + "_box")
	if tex == null:
		return false
	var row: Dictionary = PIECES[piece]
	box.texture = tex
	box.set_texture_margin_all(row.corner + row.pad)
	box.set_expand_margin_all(row.pad)
	return true


static func family(id: String) -> Dictionary:
	return FAMILIES.get(id, FAMILIES.line)


static func baseline(font: Font, px: int, middle: float) -> float:
	return middle + (font.get_ascent(px) - font.get_descent(px)) * 0.5


static func fit(font: Font, words: String, width: float, preferred: int, least := CAPTION) -> int:
	var px := preferred
	while px > least and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


# Words in at most `lines` lines, the largest size that fits.
static func set_lines(font: Font, words: String, width: float, preferred: int, lines := 2) -> Dictionary:
	for px in range(preferred, CAPTION - 1, -1):
		var out := PackedStringArray([""])
		for word in words.split(" ", false):
			var longer := word if out[-1] == "" else out[-1] + " " + word
			if out[-1] != "" and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
				out.append(word)
			else:
				out[-1] = longer
		var widest := 0.0
		for line in out:
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		if (out.size() <= lines and widest <= width) or px == CAPTION:
			return {"px": px, "lines": _even(font, out, px) if out.size() == 2 else out}
	return {}


# Two lines of about one length, so no word is left alone on the second.
static func _even(font: Font, two: PackedStringArray, px: int) -> PackedStringArray:
	var words := " ".join(two).split(" ")
	var best := two
	var least := INF
	for cut in range(1, words.size()):
		var pair := PackedStringArray([" ".join(words.slice(0, cut)), " ".join(words.slice(cut))])
		var widest := 0.0
		for line in pair:
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		if widest < least:
			least = widest
			best = pair
	return best


# Ink on paper: the letters lie in the stock, so the light side of the press mark shows under them.
static func print_words(canvas: CanvasItem, font: Font, at: Vector2, words: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	canvas.draw_string(font, at + Vector2(0.0, 1.2), words, align, width, px, Color(1.0, 0.95, 0.82, 0.32 * ink.a))
	canvas.draw_string(font, at, words, align, width, px, ink)


# Paint on steel: a dark lip under the letters.
static func paint_words(canvas: CanvasItem, font: Font, at: Vector2, words: String, px: int, ink: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	canvas.draw_string(font, at + Vector2(0.0, 1.6), words, align, width, px, Color(0.0, 0.0, 0.0, 0.55 * ink.a))
	canvas.draw_string(font, at, words, align, width, px, ink)


# Uneven ink for a node of its own: a stamp ("wear" near 0.5) or a print on card (0.2).
static func ink(wear: float, block := Vector2.ZERO) -> ShaderMaterial:
	return _ink(wear, block, false, Color.BLACK)


# A mark cut into wood and printed in one ink.
static func woodcut(tone: Color) -> ShaderMaterial:
	return _ink(0.16, Vector2.ZERO, true, tone)


# A coloured icon printed on paper in one ink.
static func small_mark(tone: Color) -> ShaderMaterial:
	var key := ["small", tone]
	if not _inks.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = INK_SHADER
		mat.set_shader_parameter("small_mark", true)
		mat.set_shader_parameter("tone", tone)
		_inks[key] = mat
	return _inks[key]


static func _ink(wear: float, block: Vector2, cut: bool, tone: Color) -> ShaderMaterial:
	var key := [wear, block, cut, tone]
	if not _inks.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = INK_SHADER
		mat.set_shader_parameter("wear", wear)
		mat.set_shader_parameter("cut", cut)
		mat.set_shader_parameter("tone", tone)
		mat.set_shader_parameter("block", block)
		_inks[key] = mat
	return _inks[key]


# Focus on a thing is light falling on it plus one bright outline: seen in grey, and without any motion.
static func draw_focus(canvas: CanvasItem, rect: Rect2, radius := 8.0, alpha := 1.0) -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(FOCUS, alpha)
	box.set_border_width_all(4)
	box.set_corner_radius_all(int(radius))
	box.shadow_color = Color(LAMP, 0.30 * alpha)
	box.shadow_size = 12
	canvas.draw_style_box(box, rect.grow(5.0))
