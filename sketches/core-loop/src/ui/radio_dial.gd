extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const Radio := preload("res://src/core/radio.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")


const CHIP := Vector2(320.0, 46.0)
const FOLDED := Vector2(84.0, 46.0)
const PEEK := 4.0
const ELLIPSIS := "…"
const FITS_KEPT := 64
const SWOLLEN := Vector2(380.0, 110.0)
const BLURB_LINES := 2
const NAME_Y := 60.0
const BLURB_Y := 80.0
const MARGIN := 18.0
const CREDIT_GAP := 12.0
const SWELL := 2.6
const READ_S := 2.0
# A card that was cut short waits this long before it tries again, so that it does not blink between other cards.
const REST_S := 12.0
const FADE := 0.3
const METER := [3, 5, 0, 6]
const LAYERS := 4
const TEACH := 4.0
const TEACH_KEY_H := 24.0
const TEACH_KEYS := [["cl_radio_prev", "key_comma", -1], ["cl_radio_next", "key_period", 1], ["cl_radio_skip", "key_slash", 2]]

var deck
var hold_peek := Callable()
# Asked before the open card goes up over the play; `asked` is the player turning the dial.
var may_open := Callable()
var _peek_held := false
var _swell := 0.0
# A card nobody asked for that had to wait. One at most: it reads what is on the air when it opens.
var _owed := false
# The card that is open came without a press.
var _by_itself := false
var _rest := 0.0
var _light := 0.0
var _teach := 0.0
var _peek := 0.0
var _said := ""
static var _fits := {}
var _read := {}
var _bars := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _last_draw_sig: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = FOLDED


func swell(asked := false) -> void:
	if may_open.is_valid() and not may_open.call(asked):
		_owed = _owed or not asked
		return
	_owed = false
	_by_itself = not asked
	_swell = SWELL


func waits() -> bool:
	return _owed


# There is nothing left to announce: the radio is off.
func forget() -> void:
	_owed = false
	_rest = 0.0


# The place it was meant for is gone: a card that is open or waits does not come along into the next one.
func drop() -> void:
	forget()
	_swell = 0.0


# Another card took the screen: folds back to the chip. A card that came by itself and was not up long enough to be read
# waits for its turn again.
func fold() -> void:
	if _by_itself and _swell > SWELL - READ_S:
		_owed = true
		_rest = REST_S
	_swell = 0.0


# Something small is about to be read: a card that came by itself makes way, one the player asked for stays.
func make_way() -> void:
	if _by_itself and swollen():
		fold()


func teach() -> void:
	_teach = TEACH


func teaching() -> bool:
	return _teach > 0.0


static func blurb_lines(blurb: String) -> int:
	var font := UiFonts.bold()
	return roundi(font.get_multiline_string_size(blurb, HORIZONTAL_ALIGNMENT_LEFT, SWOLLEN.x - 24.0, UiTokens.CAPTION).y / font.get_height(UiTokens.CAPTION))


func swollen() -> bool:
	return _swell > 0.0


# The dial is there while somebody turns it, while it teaches its keys and while a borrowed song
# names who made it. The rest of the time the music needs no picture.
func wanted() -> bool:
	return swollen() or teaching() or (says() and String(_read.get("credit", "")) != "")


func says() -> bool:
	return not _read.get("quiet", false) and (swollen() or (_peek > 0.0 and not _peek_held))


func drawn_marks() -> bool:
	return visible and not says() and not _read.is_empty()


func contrast_words() -> PackedStringArray:
	var out := PackedStringArray()
	if not visible:
		return out
	for text in drawn_texts():
		out.append(text["text"])
	if teaching():
		for row in TEACH_KEYS:
			out.append_array(Keycap.words(Glyphs.of_action(String(row[0]), String(row[1]))))
	return out


func word_colors() -> Array[Color]:
	var out: Array[Color] = []
	if not visible:
		return out
	var append_unique := func(c: Color) -> void:
		var solid := Color(c, 1.0)
		if not out.any(func(x: Color): return x.is_equal_approx(solid)):
			out.append(solid)
	for text in drawn_texts():
		var c: Color = text["color"]
		append_unique.call(Palette.CHARCOAL.lerp(Color(c, 1.0), c.a))
	if teaching():
		var a := clampf(_teach / 0.5, 0.0, 1.0)
		append_unique.call(UiTokens.INK.lerp(Palette.SAND, a))
	return out


# Every word the chip draws: its baseline start ("at"), size ("px"), colour and, for the blurb,
# its wrap width and line cap ("wrap", "lines"). _draw(), contrast_words() and word_colors()
# all read this one list. A credit sits on the second row, by the meter, so the chip never grows
# taller for it; a swollen row draws only once the plate has grown to hold it.
func drawn_texts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _read.is_empty():
		return out
	var color := tint(String(_read.get("color", "")))
	var off: bool = _read.get("off", false)
	var credit := credit_shown()
	var credit_w := UiFonts.width(credit, UiTokens.CAPTION) if credit != "" else 0.0
	var line_w := size.x - 46.0 - 28.0 - 18.0
	if says() and line_w >= UiFonts.width("MMM", UiTokens.CAPTION):
		var pin_w := UiFonts.width("PIN", UiTokens.CAPTION) + 8.0 if _read.get("pinned", false) else 0.0
		var call := fit(String(_read.get("call", "")), line_w - pin_w, UiTokens.BODY)
		_text(out, call, Vector2(46.0, 21.0), UiTokens.BODY, Palette.SLATE if off else color)
		var dial_x := 46.0 + UiFonts.width(call, UiTokens.BODY) + 8.0
		_text(out, fit(String(_read.get("dial", "")), 46.0 + line_w - pin_w - dial_x, UiTokens.CAPTION), Vector2(dial_x, 21.0), UiTokens.CAPTION, UiTokens.quiet())
		var room := line_w - (credit_w + CREDIT_GAP if credit != "" else 0.0)
		_text(out, fit(String(_read.get("line", "")), room, UiTokens.CAPTION), Vector2(46.0, 39.0), UiTokens.CAPTION, UiTokens.quiet() if off else Palette.SAND)
		if pin_w > 0.0:
			_text(out, "PIN", Vector2(46.0 + line_w - pin_w + 8.0, 21.0), UiTokens.CAPTION, Palette.BRASS)
	_text(out, credit, Vector2(size.x - 28.0 - 18.0 - credit_w, 39.0), UiTokens.CAPTION, Palette.SAND)
	if swollen():
		var font := UiFonts.bold()
		var a := clampf(_swell / 0.4, 0.0, 1.0)
		if size.y >= NAME_Y + font.get_descent(UiTokens.BODY):
			_text(out, fit(String(_read.get("name", "")), size.x - 24.0, UiTokens.BODY), Vector2(12.0, NAME_Y), UiTokens.BODY, Color(color, a))
		var blurb := String(RadioTakes.station(String(_read.get("station", ""))).get("blurb", ""))
		var wrap := size.x - 24.0
		var foot := BLURB_Y - font.get_ascent(UiTokens.CAPTION) + font.get_multiline_string_size(blurb, HORIZONTAL_ALIGNMENT_LEFT, wrap, UiTokens.CAPTION, BLURB_LINES).y
		if blurb != "" and size.y >= foot:
			out.append({"text": blurb, "at": Vector2(12.0, BLURB_Y), "px": UiTokens.CAPTION, "color": Color(Palette.SAND, 0.75 * a), "wrap": wrap, "lines": BLURB_LINES})
	return out


static func _text(out: Array[Dictionary], text: String, at: Vector2, px: int, color: Color) -> void:
	if text != "":
		out.append({"text": text, "at": at, "px": px, "color": color})


func target_size() -> Vector2:
	var base := SWOLLEN if swollen() else (CHIP if says() else FOLDED)
	var credit := String(_read.get("credit", ""))
	if credit == "":
		return base
	var words := UiFonts.width(String(_read.get("line", "")), UiTokens.CAPTION) + CREDIT_GAP if says() else 0.0
	return Vector2(maxf(base.x, words + credit_width(credit)), base.y)


# The chip width that holds a credit whole between the knob and the meter.
static func credit_width(credit: String) -> float:
	return 46.0 + UiFonts.width(credit, UiTokens.CAPTION) + 28.0 + 18.0


# A credited track on the air keeps its credit on the chip's second row, between the knob and
# the meter, whether the chip is folded, speaking or swollen. It shows once the chip is wide
# enough to hold it whole.
func credit_shown() -> String:
	var credit := String(_read.get("credit", ""))
	if not visible or credit == "" or size.x + 0.5 < credit_width(credit):
		return ""
	return credit


static func fit(text: String, width: float, font_size: int) -> String:
	width = floorf(width)
	if width <= 0.0:
		return ""
	var key := "%s|%d|%d" % [text, int(width), font_size]
	if _fits.has(key):
		return _fits[key]
	var out := text
	if UiFonts.width(text, font_size) > width:
		var cut := text
		while cut != "" and UiFonts.width(cut.strip_edges(false, true) + ELLIPSIS, font_size) > width:
			cut = cut.left(cut.length() - 1)
		out = cut.strip_edges(false, true) + ELLIPSIS if cut != "" else ""
	if _fits.size() >= FITS_KEPT:
		_fits.clear()
	_fits[key] = out
	return out


const TINTS := {"AMBER": Palette.AMBER, "COPPER": Palette.COPPER, "SANDSTONE": Palette.SANDSTONE, "LEDGER": Palette.LEDGER,
	"ARC": Palette.ARC, "MINT": Palette.ARC, "BRASS": Palette.BRASS, "SLATE": Palette.SLATE, "RUST": Palette.RUST,
	"VERDIGRIS": Palette.VERDIGRIS, "SAND": Palette.SAND}


static func tint(name: String) -> Color:
	return TINTS.get(name, Palette.ARC)


var _dial_accum := 0.0


var _dial_poll_accum := 0.0


func _process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("horde_active", false))
	if horde_on and not visible and delta > 0.0:
		_dial_poll_accum += delta
		if _dial_poll_accum < 0.064:
			return
		_dial_poll_accum = 0.0
	else:
		_dial_poll_accum = 0.0
	if deck == null or not deck.is_live():
		visible = false
		_light = 0.0
		_said = ""
		_peek = 0.0
		_peek_held = false
		_dial_accum = 0.0
		drop()
		return
	if _owed and _rest <= 0.0:
		swell()
	_swell = maxf(0.0, _swell - delta)
	_teach = maxf(0.0, _teach - delta)
	_light = move_toward(_light, 1.0 if wanted() else 0.0, delta / FADE)
	visible = _light > 0.0
	self_modulate.a = _light
	if not _peek_held:
		_peek = maxf(0.0, _peek - delta)
	_dial_accum += delta
	if _dial_accum < 0.05 and not _last_draw_sig.is_empty():
		return
	# The chip eases by the time since its last step, so it settles at the same pace at any clock.
	var step := _dial_accum
	_dial_accum = 0.0
	_read = deck.reading()
	var said := "%s|%s|%s" % [_read.get("call", ""), _read.get("dial", ""), _read.get("line", "")]
	if said != _said and not _read.get("quiet", false):
		if _said != "":
			_peek = PEEK
		_said = said
	_peek_held = _peek > 0.0 and hold_peek.is_valid() and bool(hold_peek.call())
	var engine = deck.music_engine()
	for i in LAYERS:
		var want := 0.0
		if engine != null and not _read.get("off", false):
			want = clampf(float(engine.layer_gain(METER[i])), 0.0, 1.0)
			var beat: int = maxi(1, engine.beat_len())
			want *= 0.75 + 0.25 * (1.0 - float(engine.clock % beat) / beat)
		_bars[i] = move_toward(_bars[i], want, delta * 6.0)
	var want := target_size()
	size = size.lerp(want, clampf(step * 4.0, 0.0, 1.0))
	if size.distance_to(want) < 0.5:
		size = want
	var screen := get_viewport().get_visible_rect().size
	var top := ScreenRegions.rect("top", screen)
	position = Vector2(screen.x - size.x - MARGIN, top.position.y + 12.0)
	var draw_sig := [said, String(_read.get("station", "")), String(_read.get("color", "")), String(_read.get("credit", "")),
		bool(_read.get("off", false)), bool(_read.get("pinned", false)),
		says(), _swell > 0.0, _teach > 0.0, size.round(), position.round(),
		roundi(_bars[0] * 32.0), roundi(_bars[1] * 32.0), roundi(_bars[2] * 32.0), roundi(_bars[3] * 32.0)]
	if draw_sig != _last_draw_sig:
		_last_draw_sig = draw_sig
		queue_redraw()


func _draw() -> void:
	if _read.is_empty():
		return
	var color := tint(String(_read.get("color", "")))
	var off: bool = _read.get("off", false)
	var plate := Rect2(Vector2.ZERO, size)
	UiDraw.steel_plate(self, plate)
	var knob := Vector2(23.0, 23.0)
	draw_circle(knob, 15.0, Palette.CABLE)
	draw_circle(knob, 12.0, Color(0.08, 0.09, 0.09) if off else color.darkened(0.45))
	var stops := Radio.dial()
	var at := float(maxi(0, stops.find(_read.get("station", ""))))
	var angle := lerpf(deg_to_rad(140.0), deg_to_rad(400.0), at / maxf(1.0, stops.size() - 1.0))
	draw_line(knob, knob + Vector2(cos(angle), sin(angle)) * 11.0, Palette.SAND if not off else Palette.SLATE, 2.5)
	var meter_w := 4.0 * 7.0
	for i in LAYERS:
		var h := 4.0 + _bars[i] * 26.0
		var bx := size.x - meter_w - 10.0 + i * 7.0
		draw_rect(Rect2(bx, 40.0 - h, 5.0, h), Color(color, 0.35 + 0.65 * _bars[i]) if not off else Color(Palette.SLATE, 0.4))
	var font := UiFonts.bold()
	for text in drawn_texts():
		if text.has("wrap"):
			draw_multiline_string(font, text["at"], text["text"], HORIZONTAL_ALIGNMENT_LEFT, text["wrap"], text["px"], text["lines"], text["color"])
		else:
			draw_string(font, text["at"], text["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, text["px"], text["color"])
	if teaching():
		_draw_keys(color)


func _draw_keys(color: Color) -> void:
	var a := clampf(_teach / 0.5, 0.0, 1.0)
	var y := size.y + 8.0 + TEACH_KEY_H * 0.5
	# The row ends at the chip's right edge, so it stays on screen under a folded chip.
	var x := size.x - _keys_width()
	for row in TEACH_KEYS:
		var key := Glyphs.of_action(String(row[0]), String(row[1]))
		var cap := Keycap.size_of(key, TEACH_KEY_H)
		Keycap.draw(self, Vector2(x + cap.x * 0.5, y), key, Color(Palette.SAND, a), TEACH_KEY_H)
		x += cap.x + 6.0
		var arrow := 14.0 if int(row[2]) != 2 else 22.0
		_draw_arrow(Vector2(x + arrow * 0.5, y), int(row[2]), Color(color, a))
		x += arrow + 14.0


func _keys_width() -> float:
	var width := 0.0
	for row in TEACH_KEYS:
		var key := Glyphs.of_action(String(row[0]), String(row[1]))
		width += Keycap.size_of(key, TEACH_KEY_H).x + 6.0 + (14.0 if int(row[2]) != 2 else 22.0) + 14.0
	return width - 14.0


func _draw_arrow(at: Vector2, kind: int, color: Color) -> void:
	var h := 6.0
	var heads := [at] if kind != 2 else [at + Vector2(-4.0, 0.0), at + Vector2(4.0, 0.0)]
	var dir := -1.0 if kind == -1 else 1.0
	for c in heads:
		draw_colored_polygon(PackedVector2Array([c + Vector2(dir * h, 0.0), c + Vector2(-dir * h * 0.6, -h), c + Vector2(-dir * h * 0.6, h)]), color)
