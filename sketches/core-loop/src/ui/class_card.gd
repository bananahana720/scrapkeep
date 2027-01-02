extends Button

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KeycapView := preload("res://src/ui/keycap_view.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const PICTURE := "res://assets/ui/pilots/%s.png"
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const CosmeticWear := preload("res://src/core/cosmetic_wear.gd")
const Achievements := preload("res://src/core/achievements.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const Makers := preload("res://src/ui/makers.gd")


const MIN_ICON_SIDE := 28.0
const HEIGHT := 600.0
const PAD := 18.0
const PREVIEW_H := 300.0
const PREVIEW_TOP := 54.0
const PITCH_H := 58.0
const ROW_GAP := 4.0
const PREVIEW_MIN := 150.0
const RATE := 9.0
const MOVE_WIDTH := 216.0
const CELL_ICON := 28.0
const WORD_SIZE := UiTokens.CAPTION
const SHAKE := 0.25
const LOCK_DIM := 0.88
const LOCK_COLOUR := 0.75
# The stamp a pilot is hired with.
const STOCK := Color(0.95, 0.85, 0.68)
const HIRED := "HIRED"
const STAMP_S := 0.09
# A locked pilot waits in shade: most of their own colour, cooled and dimmed, inside a rim of it that keeps the
# silhouette sharp.
const LOCK_SHADE := """shader_type canvas_item;
uniform float level = 0.9;
uniform float colour = 0.6;
uniform vec4 rim = vec4(1.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 shaded = mix(vec3(lum), c.rgb, colour) * vec3(0.9, 0.93, 1.0) * level;
	vec2 step_by = TEXTURE_PIXEL_SIZE * 2.0;
	float near = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		near = max(near, texture(TEXTURE, UV + vec2(cos(a), sin(a)) * step_by).a);
	}
	float edge = clamp(near - c.a, 0.0, 1.0);
	COLOR = vec4(mix(shaded, rim.rgb, edge), max(c.a, edge));
}
"""


class LockGlyph extends Control:
	var portrait: Texture2D
	var accent: Color

	func _draw() -> void:
		var w := minf(size.x, size.y)
		var at := size * 0.5
		draw_circle(at, w * 0.53, Palette.CHARCOAL)
		draw_arc(at, w * 0.53, 0.0, TAU, 32, accent, 2.0, true)
		if portrait != null:
			draw_texture_rect(portrait, Rect2(at - Vector2.ONE * w * 0.5, Vector2.ONE * w), false, Color("a9b7ce"))
		var radius := maxf(10.0, w * 0.29)
		var pin := at + Vector2.ONE * w * 0.28
		draw_circle(pin, radius + 1.0, UiDraw.OUTLINE)
		draw_arc(pin - Vector2.DOWN * radius * 0.17, radius * 0.34, PI, TAU, 16, Palette.LEDGER_CREAM, 2.0, true)
		draw_rect(Rect2(pin - Vector2(0.55, 0.2) * radius, Vector2(1.1, 0.84) * radius), Palette.SODIUM)
		draw_circle(pin + Vector2.DOWN * radius * 0.16, 1.6, UiDraw.OUTLINE)


class Swatch extends Control:
	const FACE := 26.0
	const TARGET := 44.0
	var color := Color.WHITE
	var edge := Color.WHITE
	signal clicked

	func _draw() -> void:
		var face := Rect2((size - Vector2(FACE, FACE)) * 0.5, Vector2(FACE, FACE))
		draw_rect(face, color)
		draw_rect(face, edge, false, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit()
			accept_event()

static var reduced_motion := false

var def: Resource
var key := ""
# Which column of the row the card stands in.
var column := 0
var openness := 0.0
class Portrait extends TextureRect:
	var paint_id := ""

	func playing() -> bool:
		return false


var _portrait: Portrait
var _live
var preview:
	get: return _live if _live != null else _portrait
var _details: Array[CanvasItem] = []
var _cells: Array = []
var _box: VBoxContainer
var _preview_h := PREVIEW_H
var _compact := false
var _name_label: Label
var _line: Label
var _serial := 0
var locked := false
var hint_text := ""
var _lock
var _hint: Label
var _paint_row: HBoxContainer
var _swatch
var _paint_label: Label
var _alt_row: HBoxContainer
var _alt_cap: KeycapView
var _alt_button: Button
var _profile
var _sitting := false
var _shake := 0.0
var _styles := {}
var _backing: PageShell.PlateBacking
# The card's width glides; its words and picture are laid out for one of two widths and clipped to whatever it is.
var _full_h := 0.0
var _closed_w := 0.0
var _open_w := 0.0
var _face_w := 0.0
var _faded_in := 1.0
var _window: Control
var _spacer: Control
var _heading: HBoxContainer
var _made := false
var _stamped := -1.0
var _top: Control


func _init(class_def: Resource = null, key_id := "", width := 420.0, height := HEIGHT) -> void:
	def = class_def
	key = key_id
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(width, height)
	_compact = height < HEIGHT
	_full_h = height
	_closed_w = width
	_open_w = width
	_face_w = width
	if _compact:
		_preview_h = height - PREVIEW_TOP - PAD - PITCH_H - ROW_GAP
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accessibility_name = String(def.display_name) if def != null else ""
	var color: Color = ClassDef.screen_color(def.color) if def != null else Palette.SAND
	_serial = hash(def.id) if def != null else 0
	add_theme_stylebox_override("normal", _frame(Color(color, 0.6), 2))
	add_theme_stylebox_override("hover", _frame(color, 3))
	add_theme_stylebox_override("pressed", _frame(Palette.AMBER, 4))
	add_theme_stylebox_override("focus", _frame(color.lightened(0.35), 4, false))
	add_theme_stylebox_override("disabled", _frame(Color(color, 0.3), 2))
	mouse_entered.connect(_on_hover)
	pressed.connect(_on_pressed)
	if def == null:
		return
	_window = Control.new()
	_window.clip_contents = true
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.position = Vector2(PAD, PREVIEW_TOP)
	add_child(_window)
	_portrait = Portrait.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.custom_minimum_size = Vector2(width - 2.0 * PAD, _preview_h)
	var path := PICTURE % def.id
	if ResourceLoader.exists(path):
		_portrait.texture = load(path)
	_window.add_child(_portrait)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(ROW_GAP))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(box)
	_box = box
	_spacer = Control.new()
	_spacer.custom_minimum_size.y = _preview_h
	_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_spacer)
	_backing = PageShell.attach_plate_backing(self, UiTokens.Hand.KEEPER)
	_backing.accent_override = color
	_heading = _name_row(color.lightened(0.22) if _compact else color)
	_heading.position.x = PAD
	add_child(_heading)
	var fantasy_text := ClassKit.fantasy(def)
	var line := _text(fantasy_text, UiTokens.BODY, Palette.SAND)
	line.custom_minimum_size.y = PITCH_H
	# A narrow closed card hides the line, so its many short rows there may not push the picture smaller.
	line.clip_text = true
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line = line
	box.add_child(line)
	_hint = _text("", UiTokens.CAPTION, Palette.AMBER)
	_hint.add_theme_constant_override("line_spacing", -2)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var plate = ScrapFrame.hand_tag(UiTokens.Hand.KEEPER, _serial + 6)
	plate.hole = false
	plate.border_color = color
	plate.content_margin_left = 5.0
	plate.content_margin_right = 5.0
	_hint.add_theme_stylebox_override("normal", plate)
	_hint.visible = false
	line.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _compact:
		_build_overlay(width)
		var moves := VBoxContainer.new()
		moves.add_theme_constant_override("separation", 0)
		moves.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(moves)
		for record in _moves(ClassKit.card_keys(def)):
			moves.add_child(_cell(record, color))
		_details.append(moves)
		_build_alt_row(box, color)
	_dress_made()
	_fit_face()
	_lay_out()
	_apply()


# Printed card instead of a painted plate. The picture is a photograph glued onto it.
func _dress_made() -> void:
	_made = Makers.pages != ""
	if not _made:
		return
	_backing.visible = false
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for label: Label in [_name_label, _line] + _cells.map(func(cell: Dictionary) -> Label: return cell["label_node"]):
		if label != null:
			label.add_theme_color_override("font_color", Makers.PRINT)
	_name_label.add_theme_font_override("font", Makers.poster_face())
	_hint.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_hint.add_theme_color_override("font_color", Makers.FLAP_INK)
	var _moved := _name_label.item_rect_changed.connect(queue_redraw)
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.material = Makers.ink(0.42)
	var _drawn := _top.draw.connect(_draw_stamp)
	add_child(_top)


func _draw_stock() -> void:
	var body := Rect2(Vector2.ZERO, size)
	if locked:
		Makers.draw(self, "well", body, Color(1.15, 1.15, 1.15) if is_open() else Color.WHITE)
	else:
		Makers.draw(self, "note", body, STOCK)
		draw_rect(Rect2(_window.position, Vector2(_window.size.x, _preview_h)).grow(5.0), Color("f2ead8"))
	if is_open():
		Makers.draw_focus(self, body, 6.0)


func _draw_stamp() -> void:
	if _stamped < 0.0:
		return
	var down := 1.0 if still() else clampf(_stamped / STAMP_S, 0.0, 1.0)
	var font := Makers.poster_face()
	var px := 64
	var wide := font.get_string_size(HIRED, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tone := Color(Makers.STAMP, 0.95 * down)
	_top.draw_set_transform(Vector2(size.x * 0.5, PREVIEW_TOP + _preview_h * 0.86), -0.14, Vector2.ONE * lerpf(1.7, 1.0, down * down) * minf(1.0, (size.x - 40.0) / (wide + 40.0)))
	var frame := Rect2(-wide * 0.5 - 18.0, -42.0, wide + 36.0, 84.0)
	_top.draw_rect(frame, Color(STOCK, 0.88 * down))
	_top.draw_rect(frame.grow(-5.0), tone, false, 5.0)
	_top.draw_string(font, Vector2(-wide * 0.5, Makers.baseline(font, px, 0.0)), HIRED, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tone)
	_top.draw_set_transform(Vector2.ZERO)


# The row's widths: what the card takes when another is chosen, and when it is.
func span(closed_width: float, open_width: float) -> void:
	_closed_w = closed_width
	_open_w = open_width
	_face_w = closed_width
	if def == null:
		return
	_portrait.custom_minimum_size.x = open_width - 2.0 * PAD
	_fit_face()
	set_room(closed_width, 1.0)


# A card hangs down to its moves as it opens. `open` is 0 for a card at rest and 1 for the chosen one.
func set_room(width: float, open: float) -> void:
	var height := custom_minimum_size.y if _compact else roundf(lerpf(_rest_height(), _clue_height() if locked else _full_h, open))
	var room := Vector2(width, height)
	if room == custom_minimum_size and room == size:
		return
	custom_minimum_size = room
	size = room
	_lay_out()
	queue_redraw()


func _rest_height() -> float:
	return PREVIEW_TOP + _preview_h + PAD


# A locked pilot's card has its clue under the picture, and no moves.
func _clue_height() -> float:
	return _rest_height() + ROW_GAP + maxf(_line.custom_minimum_size.y, _hint.get_combined_minimum_size().y)


func set_wide(wide: bool, now: bool) -> void:
	var face := _open_w if wide else _closed_w
	if face == _face_w:
		return
	_face_w = face
	_faded_in = 1.0 if now or still() else 0.0
	_fit_face()
	_lay_out()
	_apply()


func still() -> bool:
	return reduced_motion


func _lay_out() -> void:
	if _box == null:
		return
	var height := custom_minimum_size.y
	var inner := custom_minimum_size.x - 2.0 * PAD
	_window.size = Vector2(inner, height - PREVIEW_TOP - PAD)
	_box.size = Vector2(_face_w - 2.0 * PAD, _full_h - PREVIEW_TOP - PAD)
	_box.position.x = floorf((inner - _box.size.x) * 0.5)
	_portrait.size = Vector2(_open_w - 2.0 * PAD, _preview_h)
	_portrait.position.x = floorf((inner - _portrait.size.x) * 0.5)
	if _live != null:
		_live.size = _portrait.size
		_live.position = _portrait.position
		_live.set_window(inner)
	_heading.size = Vector2(inner, PREVIEW_TOP)
	if _paint_row != null:
		_paint_row.size.x = inner


func _fit_face() -> void:
	if _box == null:
		return
	var room := _face_w - 2.0 * PAD
	_fit_name(_face_w)
	_line.add_theme_font_size_override("font_size", _fantasy_size(_line.text, room))
	_hint.add_theme_font_size_override("font_size", _fantasy_size(_hint.text, room - 12.0))
	# A card that will widen keeps its move names for then, so they never wrap and the picture keeps its height.
	var named := _open_w <= _closed_w or room >= MOVE_WIDTH
	for cell in _cells:
		var label: Label = cell["label_node"]
		label.visible = named
		label.text = _move_name(cell["words"])
		label.get_parent().custom_minimum_size.x = minf(floorf(room), MOVE_WIDTH) if named else 0.0


func moves_shown() -> Array:
	return _cells.map(func(c): return {"icon": c["icon"], "words": c["words"]})


func move_rows() -> Array:
	return _cells.map(func(c): return c["icon_node"].get_parent())


func name_label() -> Label:
	return _name_label


func fantasy_label() -> Label:
	return _line


func laid_out() -> bool:
	return _box == null or (_box.size.x > 1.0 and _line.size.x > 1.0)


func overflow() -> float:
	if _box == null:
		return 0.0
	return maxf(0.0, _box.get_combined_minimum_size().y - (_full_h - PREVIEW_TOP - PAD))


func shrink_preview(by: float) -> void:
	if preview == null or by <= 0.0 or _compact:
		return
	_preview_h = maxf(PREVIEW_MIN, PREVIEW_H - by)
	_portrait.custom_minimum_size.y = _preview_h
	_spacer.custom_minimum_size.y = _preview_h
	_portrait.size.y = _preview_h
	if _live != null:
		_live.custom_minimum_size.y = _preview_h
		_live.size.y = _preview_h
	var top := PREVIEW_TOP + _preview_h - 40.0
	_paint_row.position.y = top
	queue_redraw()


func is_open() -> bool:
	return has_focus()


func reset() -> void:
	openness = 0.0
	_stamped = -1.0
	if _top != null:
		_top.queue_redraw()
	_shake = 0.0
	rotation = 0.0
	_faded_in = 1.0
	_apply()
	queue_redraw()
	if _live != null:
		if _live.prepared():
			_live.reset()
		else:
			retire_preview()


func retire_preview() -> void:
	if _live != null:
		_live.free()
		_live = null
		_portrait.show()


func prepare_preview(script: Script, first_draws: Node = null) -> void:
	if locked:
		return
	if _live == null:
		_live = script.new(def, _portrait.size, false, true)
		_window.add_child(_live)
		_window.move_child(_live, 0)
		_live.profile = _profile
		_live.paint_id = _portrait.paint_id
		_live.open = openness
		_lay_out()
		return
	if not _live.prepared():
		_live.prepare_next(first_draws)
	elif is_inside_tree() and _portrait.visible:
		# The live viewport drew beneath the portrait on the preceding frame.
		_portrait.hide()


func portrait_texture() -> Texture2D:
	return _portrait.texture


# The shot owns the already fitted cockpit until the run starts or the player backs out.
func move_to_shot(shot: Control) -> void:
	if _live == null or not _live.prepared():
		return
	_live.reparent(shot, false)
	_live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_live.set_window(shot.size.x)
	_live.open = 1.0
	_live = null
	_portrait.show()


func preview_visible() -> bool:
	return _live != null and not _portrait.visible


func words() -> String:
	return "%s. %s" % [def.display_name, ClassKit.fantasy(def)] if def != null else ""


func _build_overlay(width: float) -> void:
	var top := PREVIEW_TOP + _preview_h - 40.0
	var span := Vector2(width - 2.0 * PAD, 34.0)
	_paint_row = HBoxContainer.new()
	_paint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_paint_row.add_theme_constant_override("separation", 8)
	_paint_row.position = Vector2(PAD, top)
	_paint_row.size = span
	_paint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint_row.visible = false
	add_child(_paint_row)
	_swatch = Swatch.new()
	_swatch.custom_minimum_size = Vector2(Swatch.TARGET, Swatch.TARGET)
	_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_swatch.clicked.connect(func(): if openness > 0.5: cycle_paint())
	_paint_row.add_child(_swatch)
	_paint_label = _text("", UiTokens.BODY, Palette.SAND)
	_paint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_paint_row.add_child(_paint_label)
	_details.append(_paint_row)


func _build_alt_row(parent: BoxContainer, color: Color) -> void:
	_alt_row = HBoxContainer.new()
	_alt_row.name = "AltLoadoutRow"
	_alt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_alt_row.add_theme_constant_override("separation", UiTokens.GAP_XS)
	_alt_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_alt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alt_row.visible = false
	parent.add_child(_alt_row)
	_alt_cap = KeycapView.new("pad_y" if Glyphs.is_pad() else "key_l", Palette.SAND, 20.0)
	_alt_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_alt_row.add_child(_alt_cap)
	_alt_button = Button.new()
	_alt_button.name = "AltLoadoutButton"
	_alt_button.focus_mode = Control.FOCUS_ALL
	_alt_button.expand_icon = true
	_alt_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_alt_button.add_theme_font_override("font", UiFonts.bold())
	_alt_button.add_theme_font_size_override("font_size", UiTokens.CAPTION)
	_alt_button.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_alt_button.add_theme_color_override("font_hover_color", UiTokens.TEXT)
	_alt_button.add_theme_color_override("font_focus_color", UiTokens.TEXT)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var tag = ScrapFrame.hand_tag(UiTokens.Hand.KEEPER, _serial + 5)
		tag.border_color = Palette.AMBER if st in ["hover", "pressed", "focus"] else Color(color, 0.75)
		_alt_button.add_theme_stylebox_override(st, tag)
	_alt_button.pressed.connect(func(): if openness > 0.5: cycle_alt_loadout())
	_alt_row.add_child(_alt_button)
	_details.append(_alt_row)


func hint_rect() -> Rect2:
	return _hint.get_global_rect() if _hint.visible else Rect2()


func set_locked(is_locked: bool, hint := "") -> void:
	locked = is_locked
	if locked:
		retire_preview()
	hint_text = hint
	if def == null:
		return
	var color: Color = ClassDef.screen_color(def.color)
	var edge := Palette.SLATE if locked else color
	if _styles.is_empty():
		for state in ["normal", "hover", "pressed", "focus"]:
			_styles[state] = get_theme_stylebox(state)
	if _made:
		_portrait.visible = locked or _live == null or _portrait.visible
		_name_label.add_theme_color_override("font_color", Makers.FLAP_INK if locked else Makers.PRINT)
	elif locked:
		add_theme_stylebox_override("normal", _frame(Color(edge, 0.7), 2))
		add_theme_stylebox_override("hover", _frame(edge, 3))
		add_theme_stylebox_override("pressed", _frame(edge, 3))
		add_theme_stylebox_override("focus", _frame(edge.lightened(0.3), 4, false))
	else:
		for state in _styles:
			add_theme_stylebox_override(state, _styles[state])
	_lock.visible = locked
	_hint.text = hint_text if hint_text != "" else "Locked"
	_hint.add_theme_font_size_override("font_size", _fantasy_size(_hint.text, _face_w - 2.0 * PAD - 12.0))
	accessibility_description = _hint.text if locked else ""
	_hint.visible = locked
	if locked:
		var shade := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = LOCK_SHADE
		shade.shader = shader
		shade.set_shader_parameter("level", LOCK_DIM)
		shade.set_shader_parameter("colour", LOCK_COLOUR)
		shade.set_shader_parameter("rim", color.lightened(0.2))
		_portrait.material = shade
		if _backing != null:
			_backing.modulate = Color(0.68, 0.68, 0.72, 0.92)
	else:
		_portrait.material = null
		if _backing != null:
			_backing.modulate = Color.WHITE
	if _paint_row != null:
		_paint_row.visible = not locked and owns_paint()
	if _alt_row != null:
		_alt_row.visible = not locked and owns_alt()
	_fit_face()
	if locked:
		set_room(custom_minimum_size.x, float(is_open()))
	_apply()
	queue_redraw()


func bind_profile(profile, sitting := false) -> void:
	_profile = profile
	_sitting = sitting
	if _live != null:
		_live.profile = profile
	queue_redraw()
	if _paint_row == null:
		return
	_paint_row.visible = not locked and owns_paint()
	_show_paint()
	_show_alt()


func alt_options() -> Array:
	var out: Array = [""]
	if _profile == null or def == null:
		return out
	for id in MetaOptions.alt_loadouts_for(String(def.id)):
		if MetaOptions.alt_loadout_open(id, _profile, _sitting):
			out.append(id)
	return out


func owns_alt() -> bool:
	return alt_options().size() > 1


func alt_shown() -> String:
	if _profile == null or def == null:
		return ""
	var eq := MetaOptions.equipped_alt_loadouts(_profile, String(def.id), false, _sitting)
	for slot in eq:
		return String(eq[slot])
	return ""


func cycle_alt_loadout() -> String:
	if locked or not owns_alt() or _profile == null or def == null:
		return ""
	var opts := alt_options()
	var current := alt_shown()
	var next: String = opts[(opts.find(current) + 1) % opts.size()]
	var eq := MetaOptions.equipped_alt_loadouts(_profile, String(def.id), false, _sitting)
	for slot in eq.keys():
		MetaOptions.clear_alt_loadout(_profile, String(def.id), String(slot))
	if next != "":
		MetaOptions.equip_alt_loadout(_profile, next, _sitting)
	if _profile.can_save:
		_profile.save()
	_show_alt()
	return next


func _show_alt() -> void:
	if _alt_row == null or _alt_button == null:
		return
	var has := not locked and owns_alt()
	_alt_row.visible = has
	var current := alt_shown()
	_alt_button.icon = Icons.texture("rel_alt_loadout")
	if current == "":
		_alt_button.text = "Stock kit"
	else:
		_alt_button.text = String(MetaOptions.alt_loadout(current).get("name", current))
	_refresh_alt_cells(current)


func _refresh_alt_cells(current: String) -> void:
	if def == null or _cells.is_empty():
		return
	var all_keys := ClassKit.card_keys_for(def, _profile, _sitting)
	for rec in all_keys:
		if current != "" and rec.get("alt_id") == current:
			_alt_button.icon = Icons.texture(String(rec["icon"]))
	var recs := _moves(all_keys)
	for i in mini(recs.size(), _cells.size()):
		var rec: Dictionary = recs[i]
		var cell: Dictionary = _cells[i]
		cell["icon"] = String(rec["icon"])
		if cell.has("icon_node") and is_instance_valid(cell["icon_node"]):
			var icon_node: TextureRect = cell["icon_node"]
			icon_node.texture = Icons.texture(cell["icon"])
			icon_node.modulate = Icons.tint(cell["icon"], cell.get("color", Palette.SAND))
		var words := String(rec["words"])
		cell["words"] = words
		cell["label_node"].text = _move_name(words)
	queue_redraw()


func paint_options() -> Array:
	var out: Array = [""]
	for id in Cosmetics.for_slot("paint", def.id, paint_shown()):
		if CosmeticWear.owns(_profile, id):
			out.append(id)
	return out


func owns_paint() -> bool:
	if _profile == null or def == null:
		return false
	if paint_shown() != "":
		return true
	for id in Cosmetics.for_slot("paint", def.id, paint_shown()):
		if not Cosmetics.row(id)["starter"] and CosmeticWear.owns(_profile, id):
			return true
	return false


func paint_shown() -> String:
	return CosmeticWear.worn(_profile, def.id, "paint")


func cycle_paint() -> String:
	if locked or not owns_paint():
		return ""
	var options := paint_options()
	var next: String = options[(options.find(paint_shown()) + 1) % options.size()]
	_profile.equip(def.id, "paint", next)
	_profile.save()
	_show_paint()
	return next


func _show_paint() -> void:
	var id := paint_shown()
	_portrait.paint_id = id
	if _live != null:
		_live.paint_id = id
	if id == "":
		_swatch.color = Color(Palette.SAND, 0.15)
		_swatch.edge = Color(Palette.SAND, 0.7)
		_paint_label.visible = false
	else:
		_swatch.color = Cosmetics.row(id)["tint"]
		_swatch.edge = Palette.SAND
		_paint_label.text = Cosmetics.row(id)["name"]
		_paint_label.visible = true
	_swatch.queue_redraw()


static func unlock_hint(def, progress) -> String:
	if def.starter:
		return ""
	var unlock: Dictionary = def.unlock
	if unlock.is_empty() and ClassDef.by_id(def.id) != null:
		unlock = ClassDef.by_id(def.id).unlock
	var label := String(unlock.get("label", ""))
	if label == "":
		return ""
	var id: String = ClassDef.unlock_row(String(unlock.get("by", "")))
	var need := int(Achievements.row(id).get("count", 1))
	if need <= 1:
		return label
	var have := mini(int(progress.count_of(id)) if progress != null else 0, need)
	return "%s (%d/%d)" % [label, have, need]


func _on_pressed() -> void:
	if locked:
		_shake = SHAKE
	elif _made and _stamped < 0.0:
		_stamped = 0.0


func _gui_input(event: InputEvent) -> void:
	if preview_visible() and preview.look_input(event):
		accept_event()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X and is_open() and not locked:
		cycle_paint()
		accept_event()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y and is_open() and not locked and owns_alt():
		cycle_alt_loadout()
		accept_event()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P and is_open() and not locked:
		cycle_paint()
		accept_event()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L and is_open() and not locked and owns_alt():
		cycle_alt_loadout()
		accept_event()


func _name_row(color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_id := Icons.class_icon_id(def.id)
	_lock = LockGlyph.new()
	_lock.portrait = Icons.texture(icon_id) if Icons.from_file(icon_id) else Icons.shape(def.shape)
	_lock.accent = color
	_lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lock.visible = false
	row.add_child(_lock)
	# A neighbour taking focus dims the whole card, including the pilot's name.
	var name_label := _text(def.display_name, UiTokens.HEADING, UiTokens.lift_contrast(color, Palette.CHARCOAL, 7.0))
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label = name_label
	row.add_child(name_label)
	return row


func _fit_name(width: float) -> void:
	var available := width - 2.0 * PAD
	if locked:
		var side := clampf(available - 8.0 - UiFonts.width(def.display_name, UiTokens.LABEL), MIN_ICON_SIDE, 38.0)
		_lock.custom_minimum_size = Vector2.ONE * side
		available -= side + 8.0
	var font_size := UiTokens.LABEL if _compact else UiTokens.HEADING
	while font_size > UiTokens.CAPTION and UiFonts.width(def.display_name, font_size) > available:
		font_size -= 1
	_name_label.add_theme_font_size_override("font_size", font_size)


# The four moves on the bar. What sits on Shift, Ctrl and the harpoon key is learned by driving.
func _moves(records: Array[Dictionary]) -> Array[Dictionary]:
	return records.filter(func(record: Dictionary) -> bool: return record["row"] == "bar")


func _move_name(words: String) -> String:
	return words if _face_w - 2.0 * PAD >= MOVE_WIDTH else "\n".join(words.split(" ", false, 1))


func _cell(record: Dictionary, color: Color) -> BoxContainer:
	var cell := HBoxContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_theme_constant_override("separation", 8)
	cell.custom_minimum_size.y = CELL_ICON
	cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var icon := TextureRect.new()
	icon.texture = Icons.texture(record["icon"])
	icon.modulate = Icons.tint(record["icon"], color)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * CELL_ICON
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(icon)
	var words: String = record["words"]
	var label := _text(words, WORD_SIZE, Palette.SAND)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_constant_override("line_spacing", -2)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(label)
	_cells.append({"icon": record["icon"], "icon_node": icon, "label_node": label, "color": color, "words": words})
	return cell


func _fantasy_size(value: String, room: float) -> int:
	var font := UiFonts.bold()
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var size_px := UiTokens.BODY
	while size_px > UiTokens.CAPTION:
		var line_h := font.get_height(size_px)
		var measured := font.get_multiline_string_size(value, HORIZONTAL_ALIGNMENT_CENTER, room, size_px, -1, flags)
		if measured.y <= line_h * 2.1:
			break
		size_px -= 1
	return size_px


func _text(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", UiFonts.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _backdrop(tint: Color) -> void:
	var top := PREVIEW_TOP
	var rect := Rect2(Vector2(PAD, top), Vector2(size.x - 2.0 * PAD, _preview_h))
	if locked:
		draw_rect(rect, Palette.CHARCOAL.lerp(tint, 0.12))
		# A soft pool of the pilot's colour behind them.
		var reach := minf(rect.size.x, rect.size.y) * 0.62
		for i in 6:
			draw_circle(rect.get_center(), reach * (1.0 - i * 0.14), Color(tint, 0.045))
		return
	if _compact:
		draw_rect(rect, Palette.CHARCOAL.lerp(tint, 0.18 + 0.08 * openness))
		return
	var sky := Palette.VERDIGRIS.lerp(Palette.SAND, 0.35)
	var warm := Palette.SANDSTONE.darkened(0.45).lerp(tint, 0.15 + 0.1 * openness)
	var mid := rect.size.y * 0.55
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, mid)), sky)
	draw_rect(Rect2(rect.position + Vector2(0.0, mid), Vector2(rect.size.x, rect.size.y - mid)), warm)


func _frame(edge: Color, width: int, fill := true) -> StyleBox:
	return keeper_plate(edge, _serial, width, fill)


static func keeper_plate(edge: Color, serial: int, width: int, fill := true) -> StyleBox:
	var box = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, serial)
	box.border_color = edge
	box.border_width = width
	box.tape = 0.5
	box.bg_color = Color(box.bg_color, 0.0)
	box.fade = 0.0
	if not fill:
		box.rivets = false
		box.halftone = false
		box.tape = -1.0
	return box


func _on_hover() -> void:
	if not has_focus():
		grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_index() != 0 or get_viewport().gui_get_focus_owner() != null:
		return
	for action in ["ui_right", "ui_down", "ui_left", "ui_up", "ui_accept"]:
		if event.is_action_pressed(action):
			var cards := get_parent().get_children()
			(cards[-1] if action == "ui_left" else self).grab_focus()
			get_viewport().set_input_as_handled()
			return


func _process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta)
	rotation = 0.0 if reduced_motion else sin(_shake * 70.0) * 0.035 * (_shake / SHAKE)
	var before := openness
	var target := 1.0 if is_open() else 0.0
	openness = target if reduced_motion else move_toward(openness, target, delta * RATE * (0.35 + openness))
	if _swatch != null:
		_swatch.mouse_filter = Control.MOUSE_FILTER_STOP if openness > 0.5 else Control.MOUSE_FILTER_IGNORE
	if _alt_button != null:
		_alt_button.mouse_filter = Control.MOUSE_FILTER_STOP if openness > 0.5 else Control.MOUSE_FILTER_IGNORE
	_faded_in = move_toward(_faded_in, 1.0, delta * 7.0)
	if _stamped >= 0.0 and _stamped <= STAMP_S:
		_stamped += delta
		_top.queue_redraw()
	_apply()
	if before != openness:
		queue_redraw()


func _apply() -> void:
	var k := smoothstep(0.0, 1.0, openness)
	var rival := _rival_open()
	pivot_offset = size * 0.5
	var shade := 0.9 if _made else 0.78
	modulate = Color(shade, shade, shade) if rival else Color.WHITE
	for item in _details:
		item.modulate.a = 0.0 if locked else k
	if _live != null:
		_live.open = openness
	if _heading != null:
		var seen := lerpf(0.2, 1.0, _faded_in)
		_heading.modulate.a = seen
		_line.modulate.a = seen
	if _line != null:
		var show_hint := locked and (is_open() or _compact)
		_line.self_modulate.a = float(not show_hint) * k
		_hint.modulate.a = float(show_hint)


func _rival_open() -> bool:
	if get_parent() == null or is_open():
		return false
	for card in get_parent().get_children():
		if card != self and card.has_method("is_open") and card.is_open():
			return true
	return false


func sync_glyphs() -> void:
	if _alt_cap != null:
		_alt_cap.set_key("pad_y" if Glyphs.is_pad() else "key_l")
	queue_redraw()


func _draw() -> void:
	var tint: Color = ClassDef.screen_color(def.color) if def != null else Palette.SAND
	if _made:
		_draw_stock()
		tint = Makers.FLAP_INK if locked else Makers.PRINT
	if def == null:
		return
	_backdrop(tint)
