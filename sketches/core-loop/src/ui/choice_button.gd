extends Button

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Makers := preload("res://src/ui/makers.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")


const KEY_H := 26.0
const PAD := float(UiTokens.GAP_L)

# The keyboard key that presses this button. Pages also press it by this name, whatever the player holds.
var key := ""
# The controller button that presses it from anywhere on its page, "" where it has to be chosen first.
var pad_key := ""
# A row that is about its key (the controls page) shows that key on every device.
var about_key := false
var action := ""
var waiting := false
var alert := false
# Whoever draws the whole button draws its key as well.
var bare := false
var _ink := Color.TRANSPARENT
var hand: int = UiTokens.Hand.KEEPER
var _dots := 0.0
var _backing: PageShell.PlateBacking


func _init(action_id := "", key_id := "", words := "") -> void:
	action = action_id
	key = key_id
	pad_key = "pad_b" if key_id == "key_esc" else ""
	text = words
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_font_override("font", UiFonts.bold())
	add_theme_font_size_override("font_size", UiTokens.LABEL)
	add_theme_color_override("font_pressed_color", Palette.AMBER)
	set_asking(false)
	add_theme_color_override("font_disabled_color", UiTokens.disabled(UiTokens.TEXT))
	_backing = PageShell.attach_plate_backing(self, hand)
	_plates()
	custom_minimum_size = Vector2(0.0, UiTokens.TARGET)
	_name_for_readers()


# Godot enables _process automatically when defined; keep it off unless waiting.
func _ready() -> void:
	set_process(waiting)
	add_to_group(Glyphs.GROUP)
	# A is the page's default only while nothing else is chosen.
	if pad_key == "pad_a":
		get_viewport().gui_focus_changed.connect(func(_chosen): queue_redraw())


func sync_glyphs() -> void:
	queue_redraw()


# The cap to draw: what presses this button now, on the device in hand.
func shown_key() -> String:
	if about_key or not Glyphs.is_pad() or not key.begins_with("key_"):
		return key
	if has_focus():
		return "pad_a"
	if pad_key == "pad_a" and is_inside_tree() and get_viewport().gui_get_focus_owner() != null:
		return ""
	return pad_key


func set_hand(which: int) -> void:
	hand = which
	if _backing != null:
		_backing.hand = which
		_backing.sync()
	_plates()
	queue_redraw()


func title_row(primary: bool) -> void:
	_backing.hide()
	if primary:
		set_meta("primary", true)
	else:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var raised: bool = state == "hover" or state == "pressed"
			var box := UiTokens.plate(Palette.AMBER if raised else Color("37616a"), 0)
			box.bg_color = Color("235362") if raised else Color("11333eb0")
			box.border_width_left = 5 if raised else 2
			box.corner_radius_top_right = 15
			add_theme_stylebox_override(state, box)
		add_theme_stylebox_override("focus", UiTokens.focus_ring())
	var inset := Keycap.size_of(key, KEY_H).x + PAD * 2.0
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := get_theme_stylebox(state)
		box.content_margin_left = inset
		box.content_margin_right = inset


# Stamped into another piece than a switch plate, in dark letters.
func made_of(piece: String) -> void:
	_backing.piece = piece
	_ink = Makers.PRINT
	for word: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		add_theme_color_override(word, _ink)
	_backing.queue_redraw()


func plate_rect() -> Rect2:
	return Rect2(Vector2.ZERO, size)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW and _backing != null:
		_backing.sync()


func _name_for_readers() -> void:
	if accessibility_name == "" or accessibility_name == Keycap.label(key):
		accessibility_name = text if text != "" else Keycap.label(key)


func set_asking(asking: bool) -> void:
	add_theme_color_override("font_color", UiTokens.ALERT if asking else Palette.SAND)
	add_theme_color_override("font_hover_color", UiTokens.ALERT if asking else UiTokens.TEXT)
	add_theme_color_override("font_focus_color", UiTokens.ALERT if asking else UiTokens.TEXT)


func set_key(key_id: String) -> void:
	if key_id == key:
		return
	key = key_id
	_plates()
	_name_for_readers()
	queue_redraw()


func set_waiting(on: bool) -> void:
	waiting = on
	if on:
		alert = false
	set_process(on)
	_plates()
	if _backing != null:
		_backing.sync()
	queue_redraw()


func set_alert(on: bool) -> void:
	alert = on
	if on:
		waiting = false
		set_process(false)
	for color in ["font_color", "font_hover_color", "font_focus_color"]:
		if on:
			add_theme_color_override(color, UiTokens.ALERT)
		else:
			remove_theme_color_override(color)
	if not on:
		set_asking(false)
	_plates()
	if _backing != null:
		_backing.sync()
	queue_redraw()


func refuse() -> void:
	text = "Taken"
	set_alert(true)


func _process(delta: float) -> void:
	_dots += delta
	queue_redraw()


func _edge() -> Color:
	if alert:
		return UiTokens.ALERT
	if waiting:
		return UiTokens.ACCENT
	return UiTokens.LINE


func key_pad() -> float:
	return float(UiTokens.GAP_XXL) if hand == UiTokens.Hand.ROGUE else PAD


func _plates() -> void:
	var kp := key_pad()
	var right := float(UiTokens.GAP_XXL) if hand == UiTokens.Hand.ROGUE else PAD * 1.5
	var left := maxf(kp * 1.5, right) if key == "" else kp + Keycap.size_of(key, KEY_H).x + PAD
	add_theme_stylebox_override("normal", _transparent_plate(_edge(), left, right))
	add_theme_stylebox_override("hover", _transparent_plate(Palette.SAND if _edge() == UiTokens.LINE else _edge(), left, right))
	add_theme_stylebox_override("pressed", _transparent_plate(Palette.AMBER, left, right))
	add_theme_stylebox_override("focus", _transparent_plate(UiTokens.TEXT, left, right))
	add_theme_stylebox_override("disabled", _transparent_plate(UiTokens.disabled(UiTokens.LINE), left, right))


static func _transparent_plate(edge: Color, left: float, right := PAD * 1.5) -> StyleBoxFlat:
	var box := plate(edge, 0, left, false, right)
	box.border_color = Color.TRANSPARENT
	return box


static func plate(edge: Color, width: int, left: float, fill := true, right := PAD * 1.5) -> StyleBoxFlat:
	var box := UiTokens.plate(edge, width, fill)
	box.content_margin_left = left
	box.content_margin_right = right
	return box


func _draw() -> void:
	var tint := Palette.SAND if not disabled else Color(Palette.SAND, 0.45)
	if is_hovered() and not disabled:
		tint = UiTokens.TEXT
	if waiting:
		_draw_dots()
		return
	var cap := shown_key()
	if cap != "" and not bare:
		if _ink.a > 0.0:
			tint = Makers.FLAP_INK
		Keycap.draw(self, Vector2(key_pad() + Keycap.size_of(key, KEY_H).x * 0.5, size.y * 0.5), cap, tint, KEY_H)


func _draw_dots() -> void:
	var still := _less_motion()
	var lit := 3 if still else int(_dots * 3.0) % 3 + 1
	for i in 3:
		var at := Vector2(PAD + 6.0 + i * 14.0, size.y * 0.5)
		draw_circle(at, 4.0, UiTokens.ACCENT if i < lit else UiTokens.disabled(UiTokens.ACCENT))


func _less_motion() -> bool:
	return UiTokens.reduced_motion
