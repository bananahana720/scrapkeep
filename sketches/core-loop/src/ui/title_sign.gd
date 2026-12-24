extends Control

# The title's menu as a thing that stands in Camp: a split-flap board on two pipes ("flaps"), or plates and a
# lamp arrow on one post ("post"). The choices stay the screen's own buttons; this draws what carries them
# and dresses each button as its row.

const Makers := preload("res://src/ui/makers.gd")
const Flaps := preload("res://src/ui/flaps.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const WIDTH := 490.0
const LEFT := 62.0
const TOP := 22.0
const NAME_H := 86.0
const PLAY_H := 92.0
const ROW_H := 50.0
const ROW_GAP := 5.0
const KEY_W := 82.0
const PLAY_CELLS := 8
const ROW_CELLS := 12
const FRAME := 30.0
# Evening light from the lamp over the ball: what stands in Camp takes its warmth.
const DUSK := Color(1.0, 0.83, 0.68)

var _rows: Array[Button] = []
var _note: Label
var _drawn := Rect2()


func _init() -> void:
	name = "TitleSign"
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE




# Where the column of buttons goes on this screen.
static func fit(column: VBoxContainer, title: Control) -> void:
	title.custom_minimum_size = Vector2(WIDTH, NAME_H)
	column.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	column.position = Vector2(LEFT, TOP)
	column.size = Vector2(WIDTH, 0.0)
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", int(FRAME) + 14)


static func dress(button: Button, primary: bool) -> void:
	var row := Row.new(button, primary)
	button.set_meta(&"sign_row", row)
	button.add_child(row)


func carry(actions: Control, note: Label) -> void:
	_rows.clear()
	for button in actions.get_children():
		if button is Button and button.has_meta(&"sign_row"):
			_rows.append(button)
	_note = note
	queue_redraw()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		var body := _bounds()
		if body != _drawn:
			_drawn = body
			queue_redraw()


func _bounds() -> Rect2:
	var out := Rect2()
	var mine := get_global_transform().affine_inverse()
	for row in _rows:
		if is_instance_valid(row) and row.visible:
			var box := mine * row.get_global_rect()
			out = box if out.size == Vector2.ZERO else out.merge(box)
	return out


func _draw() -> void:
	var body := _bounds()
	if body.size == Vector2.ZERO:
		return
	if Makers.title == "post":
		_draw_post(body)
	else:
		_draw_board(body)
	if _note != null and _note.visible and _note.text != "":
		var paper := get_global_transform().affine_inverse() * _note.get_global_rect()
		Makers.draw(self, "note", paper.grow_individual(20.0, 12.0, 20.0, 12.0))


func _draw_board(body: Rect2) -> void:
	var frame := body.grow(FRAME)
	for x: float in [frame.position.x + 44.0, frame.end.x - 70.0]:
		_pipe(Rect2(x, frame.position.y - 40.0, 26.0, size.y + 40.0 - frame.position.y))
	Makers.draw(self, "name", Rect2(body.position.x + 6.0, frame.position.y - 90.0, WIDTH - 12.0, (WIDTH - 12.0) * 122.0 / 760.0))
	Makers.draw(self, "case", frame, DUSK)
	Makers.draw(self, "well", body.grow(9.0), DUSK)


func _draw_post(body: Rect2) -> void:
	_pipe(Rect2(body.position.x + 40.0, 8.0, 30.0, size.y))
	Makers.draw(self, "name", Rect2(body.position.x, body.position.y - 100.0, WIDTH, WIDTH * 122.0 / 760.0))


func _pipe(rect: Rect2) -> void:
	var tex := Makers.picture("post")
	if tex != null:
		draw_texture_rect(tex, rect, false, Color(0.92, 0.70, 0.54))


# What a button looks like: its key, its flaps or plate, and the lamp that burns beside the one in focus.
class Row extends Control:
	var host: Button
	var primary := false
	var _line: Flaps
	var _lift := 0.0
	var _said := ""
	var _lit := false
	var _down := 0.0

	func _init(button: Button, first: bool) -> void:
		host = button
		button.set("bare", true)
		primary = first
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_line = Flaps.new(PLAY_CELLS if first else ROW_CELLS)
		host.custom_minimum_size = Vector2(WIDTH, PLAY_H if first else ROW_H)
		host.mouse_entered.connect(func():
			if not host.disabled:
				host.grab_focus())
		var plain := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			host.add_theme_stylebox_override(state, plain)
		for word in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_disabled_color", "font_hover_pressed_color"]:
			host.add_theme_color_override(word, Color.TRANSPARENT)
		host.pressed.connect(func(): _down = 1.0)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			# Whoever opens the board again sees the words fall in once more.
			_line.put("", false)
			_said = ""
			return
		var lit := (host.has_focus() or host.is_hovered()) and not host.disabled
		var moved := lit != _lit
		_lit = lit
		if host.text != _said:
			_said = host.text
			_line.put(_said.to_upper())
			moved = true
		moved = _line.step(delta) or moved
		var goal := 1.0 if lit else 0.0
		var next := goal if UiTokens.reduced_motion else move_toward(_lift, goal, delta / 0.10)
		moved = moved or next != _lift or _down > 0.0
		_lift = next
		_down = maxf(0.0, _down - delta * 6.0)
		if moved:
			queue_redraw()

	func _draw() -> void:
		if Makers.title == "post":
			_plate()
		else:
			_flaps()

	func _flaps() -> void:
		var light := lerpf(0.84, 1.25, _lift)
		if host.disabled:
			light = 0.66
		var from := KEY_W
		var room := Rect2(from, 2.0, size.x - from - 4.0, size.y - 4.0)
		_line.draw(self, room, 68 if primary else 38, light)
		_key(Vector2(from * 0.5, size.y * 0.5), 30.0 if primary else 26.0, light)
		if _lift > 0.0:
			Makers.draw_focus(self, Rect2(Vector2.ZERO, size).grow(-2.0), 6.0, _lift)

	func _plate() -> void:
		var tilt := 0.0 if UiTokens.reduced_motion else deg_to_rad([0.7, -0.5, 0.35, -0.9, 0.5, -0.3, 0.8][host.get_index() % 7]) * (1.0 - _lift)
		var push := Vector2(14.0 * _lift, 0.0)
		draw_set_transform(push, tilt, Vector2.ONE)
		var light := lerpf(0.80, 1.08, _lift)
		var tone := Color(light * 1.04, light * 0.90, light * 0.74)
		var font := Makers.poster_face()
		if primary:
			Makers.draw(self, "arrow", Rect2(-10.0, -14.0, size.x, size.y + 34.0), Color(light + 0.1, light + 0.1, light + 0.1))
			if _lift > 0.0:
				_outline_arrow(Rect2(-10.0, -14.0, size.x, size.y + 34.0))
			_key(Vector2(62.0, size.y * 0.5 + 3.0), 32.0, light)
			var big := Makers.fit(font, host.text, 250.0, 50)
			Makers.print_words(self, font, Vector2(120.0, Makers.baseline(font, big, size.y * 0.5 + 3.0)), host.text, big, Makers.PRINT)
		else:
			var body := Rect2(0.0, 0.0, 380.0, size.y)
			Makers.draw(self, "plate", body, tone)
			_key(Vector2(58.0, size.y * 0.5), 26.0, light)
			var px := Makers.fit(font, host.text, 250.0, 25)
			Makers.print_words(self, font, Vector2(110.0, Makers.baseline(font, px, size.y * 0.5)), host.text, px, Makers.PRINT)
			if _lift > 0.0:
				Makers.draw_focus(self, body, 7.0, _lift)
		draw_set_transform(Vector2.ZERO)

	func _outline_arrow(body: Rect2) -> void:
		var tip := body.size.y * 0.62
		var neck := body.end.x - tip
		var middle := body.get_center().y
		var half := body.size.y * 0.32
		var line := PackedVector2Array([Vector2(body.position.x, middle - half), Vector2(neck, middle - half), Vector2(neck, body.position.y),
			Vector2(body.end.x, middle), Vector2(neck, body.end.y), Vector2(neck, middle + half), Vector2(body.position.x, middle + half)])
		for outer: PackedVector2Array in Geometry2D.offset_polygon(line, 6.0, Geometry2D.JOIN_ROUND):
			outer.append(outer[0])
			draw_polyline(outer, Color(Makers.LAMP, 0.35 * _lift), 12.0, true)
			draw_polyline(outer, Color(Makers.FOCUS, _lift), 4.0, true)

	func _key(at: Vector2, height: float, light: float) -> void:
		var face: String = host.get("key")
		if face == "":
			return
		var tint := Color(Makers.FLAP_INK.r * light, Makers.FLAP_INK.g * light, Makers.FLAP_INK.b * light)
		Keycap.draw(self, at, face, tint, height, Color("16191a"), Color("7d7a70"))
