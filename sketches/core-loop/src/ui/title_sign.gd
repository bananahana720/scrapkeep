extends Control

# The title's menu as a thing that stands in Camp: plates nailed to one post, with a lamp arrow that moves to
# the chosen one ("post"), or a split-flap board on two pipes ("flaps"). The choices stay the screen's own buttons; this draws what carries them
# and dresses each button as its row.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const GLOW := preload("res://assets/ui/kit_glow.svg")
const Glyphs := preload("res://src/ui/glyphs.gd")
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
# Signs collected over the years: another tin, another length, never quite level.
const PLAY_W := 416.0
const PLATES := [
	{"piece": "plate", "width": 416.0, "tilt": 0.5}, {"piece": "plate_c", "width": 372.0, "tilt": -0.9},
	{"piece": "plate_b", "width": 398.0, "tilt": 0.6}, {"piece": "plate", "width": 350.0, "tilt": 1.1},
	{"piece": "plate_c", "width": 410.0, "tilt": -0.5}, {"piece": "plate_b", "width": 362.0, "tilt": -1.2},
	{"piece": "plate", "width": 384.0, "tilt": 0.8},
]
const POST_PLAY_H := 66.0
const POST_ROW_GAP := 11
# On a low screen the plates stand closer, so a saved run's eight still end above its edge.
const LOW_SCREEN := 800.0
const LOW_ROW_GAP := 4
const ARROW := Vector2(560.0, 136.0)
const ALONE := Vector2(548.0, 54.0)
const ARROW_S := 0.16
const LAMPS := 42
const WEAK_LAMP := 11
const RUN_S := 1.5
# The light on a plate that is not chosen; its word keeps 4.5 to 1 on the darkest tin.
const REST := 0.90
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


static func row_gap(screen_h: float) -> int:
	return LOW_ROW_GAP if screen_h < LOW_SCREEN else POST_ROW_GAP


# The lamps along the arrow's edge, from its middle in parts of its size.
static func lamp_line() -> PackedVector2Array:
	var out := PackedVector2Array()
	var w := ARROW.x
	var h := ARROW.y
	var tip := h * 0.62
	var line := [Vector2(-w * 0.5, -h * 0.32), Vector2(w * 0.5 - tip, -h * 0.32), Vector2(w * 0.5 - tip, -h * 0.5), Vector2(w * 0.5, 0.0),
		Vector2(w * 0.5 - tip, h * 0.5), Vector2(w * 0.5 - tip, h * 0.32), Vector2(-w * 0.5, h * 0.32)]
	var around := 0.0
	for i in line.size():
		around += line[i].distance_to(line[(i + 1) % line.size()])
	var pitch := around / LAMPS
	var ahead := pitch * 0.5
	for i in line.size():
		var a: Vector2 = line[i]
		var b: Vector2 = line[(i + 1) % line.size()]
		var length := a.distance_to(b)
		while ahead < length and out.size() < LAMPS:
			var at := a.lerp(b, ahead / length)
			out.append(Vector2(at.x * (1.0 - 19.0 / w) - (5.0 if at.x > w * 0.3 else 0.0), at.y * (1.0 - 19.0 / h)) / ARROW)
			ahead += pitch
		ahead -= length
	return out


static func dress(button: Button, primary: bool) -> void:
	var row := Row.new(button, primary)
	row.lamps = lamp_line()
	button.set_meta(&"sign_row", row)
	button.add_child(row)


# The arrow plate without its post, beside buttons of another make.
static func hang_alone(button: Button, actions: Control) -> void:
	for word in [&"arrow_row", &"arrow_y", &"arrow_moves"]:
		if actions.has_meta(word):
			actions.remove_meta(word)
	dress(button, true)
	button.custom_minimum_size = ALONE
	(button.get_meta(&"sign_row") as Row).reach = 24.0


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
		var sheet := paper.grow_individual(20.0, 14.0, 20.0, 12.0)
		Makers.draw(self, "note", sheet)
		if Makers.title == "post":
			Makers.draw(self, "nail", Rect2(sheet.get_center().x - 6.0, sheet.position.y + 3.0, 12.0, 12.0))


func _draw_board(body: Rect2) -> void:
	var frame := body.grow(FRAME)
	for x: float in [frame.position.x + 44.0, frame.end.x - 70.0]:
		_pipe(Rect2(x, frame.position.y - 40.0, 26.0, size.y + 40.0 - frame.position.y))
	Makers.draw(self, "name", Rect2(body.position.x + 6.0, frame.position.y - 90.0, WIDTH - 12.0, (WIDTH - 12.0) * 122.0 / 760.0))
	Makers.draw(self, "case", frame, DUSK)
	Makers.draw(self, "well", body.grow(9.0), DUSK)


func _draw_post(body: Rect2) -> void:
	_pipe(Rect2(body.position.x + 40.0, 8.0, 30.0, size.y))
	Makers.draw(self, "name", _name_on(body))


static func _name_on(body: Rect2) -> Rect2:
	return Rect2(body.position.x, body.position.y - 100.0, WIDTH, WIDTH * 122.0 / 760.0)


# The game's name on its own plate over the choices, empty while the post is not up.
func name_box() -> Rect2:
	var body := _bounds()
	return get_global_transform() * _name_on(body) if is_visible_in_tree() and body.has_area() else Rect2()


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
	var _since := 9.0
	var _arrow := 0.0
	var _arrow_off := 0.0
	var _clock := 0.0
	var lamps: PackedVector2Array
	# How far the arrow stands out over and under its plate, both together.
	var reach := 46.0

	func _init(button: Button, first: bool) -> void:
		host = button
		button.set("bare", true)
		primary = first
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_line = Flaps.new(PLAY_CELLS if first else ROW_CELLS)
		host.custom_minimum_size = Vector2(WIDTH, (POST_PLAY_H if Makers.title == "post" else PLAY_H) if first else ROW_H)
		host.mouse_entered.connect(func():
			if not host.disabled:
				host.grab_focus())
		var plain := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			host.add_theme_stylebox_override(state, plain)
		for word in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_disabled_color", "font_hover_pressed_color"]:
			host.add_theme_color_override(word, Color.TRANSPARENT)
		host.pressed.connect(func(): _down = 1.0)


	func _ready() -> void:
		add_to_group(Glyphs.GROUP)
		if host.get("pad_key") == "pad_a":
			get_viewport().gui_focus_changed.connect(func(_chosen): queue_redraw())


	func sync_glyphs() -> void:
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			# Whoever opens the board again sees the words fall in once more.
			_line.put("", false)
			_said = ""
			return
		var lit := (host.has_focus() or host.is_hovered()) and not host.disabled
		var moved := lit != _lit
		_since = 0.0 if lit and not _lit else _since + delta
		moved = moved or (lit and _since < 1.4 and not UiTokens.reduced_motion)
		if Makers.title == "post":
			moved = _move_arrow(lit, delta) or moved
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

	# One arrow for the whole post: it slides from the plate it stood on to the one that is chosen now, and stays
	# at the last one while nothing is.
	func _move_arrow(lit: bool, delta: float) -> bool:
		var post := host.get_parent()
		var at: Variant = post.get_meta(&"arrow_row") if post.has_meta(&"arrow_row") else null
		if lit or (primary and not is_instance_valid(at)):
			if at != self and is_instance_valid(at):
				at.let_go()
				post.set_meta(&"arrow_moves", not UiTokens.reduced_motion)
			post.set_meta(&"arrow_row", self)
			at = self
		var here: bool = at == self
		# On its way it passes behind the plates it leaves, so no word is ever covered.
		z_index = int(here != bool(post.get_meta(&"arrow_moves", false)))
		host.z_index = z_index
		if not here:
			return false
		var home := host.position.y + size.y * 0.5
		var was: float = post.get_meta(&"arrow_y", home)
		var now := home if UiTokens.reduced_motion else lerpf(home, was, exp(-delta / ARROW_S * 3.0))
		if absf(now - home) < 0.3:
			now = home
		post.set_meta(&"arrow_y", now)
		_arrow_off = now - home
		post.set_meta(&"arrow_moves", absf(_arrow_off) > 10.0)
		var first := _arrow == 0.0
		_arrow = 1.0
		_clock += delta
		return first or was != now or not (UiTokens.reduced_motion or FlashGuard.on)

	func let_go() -> void:
		_arrow = 0.0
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

	# How bright a plate stands that is not chosen.
	static func plate_tone(light := REST) -> Color:
		return Color(light * 1.04, light * 0.90, light * 0.74)

	func _plate() -> void:
		var light := lerpf(REST, 1.08, _lift)
		var mine: Dictionary = PLATES[host.get_index() % PLATES.size()]
		var body := Rect2(0.0, 0.0, PLAY_W if primary else mine.width, size.y)
		if _arrow > 0.0:
			var tall := minf(ARROW.y, size.y + reach)
			_draw_arrow(Rect2(-22.0, (size.y - tall) * 0.5 + _arrow_off, ARROW.x, tall))
		var nail := Vector2(body.size.x - 17.0 if primary else 17.0, size.y * 0.5)
		var turn: float = 0.0 if UiTokens.reduced_motion else deg_to_rad(mine.tilt) * (1.0 - _lift) + _swing()
		draw_set_transform_matrix(Transform2D(turn, nail) * Transform2D(0.0, -nail))
		var tone := plate_tone(light)
		Makers.draw(self, mine.piece, body, tone)
		Makers.draw(self, "nail", Rect2(nail - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), tone)
		var font := Makers.poster_face()
		_key(Vector2(54.0, size.y * 0.5), 32.0 if primary else 26.0, light)
		var px := Makers.fit(font, host.text, body.size.x - 124.0, 42 if primary else 25)
		Makers.print_words(self, font, Vector2(104.0, Makers.baseline(font, px, size.y * 0.5 + 1.0)), host.text, px, Makers.PRINT)
		if _lift > 0.0:
			Makers.draw_focus(self, body.grow(-3.0), 6.0, _lift)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	# A plate that is chosen gets a knock and swings out on its nail.
	func _swing() -> float:
		return 0.030 * exp(-_since * 3.6) * sin(_since * 13.0) if _lit else 0.0

	func _draw_arrow(body: Rect2) -> void:
		Makers.draw(self, "arrow", body, Color(1.0, 0.96, 0.90, _arrow))
		var steady := UiTokens.reduced_motion or FlashGuard.on
		for i in LAMPS:
			var at := lamps[i]
			# The light runs from the tail to the tip and starts again; one lamp has never been right.
			var run := fposmod(_clock / RUN_S - (at.x + 0.5) * 0.72, 1.0)
			var burn := 1.0 if steady else 0.26 + 0.74 * smoothstep(0.30, 0.90, run) * (1.0 - smoothstep(0.95, 1.0, run))
			if i == WEAK_LAMP:
				burn = 0.30 if steady else 0.18 + 0.30 * absf(sin(_clock * 7.3) * sin(_clock * 3.1))
			var seat := body.get_center() + at * body.size
			var reach := 26.0 * burn
			draw_texture_rect(GLOW, Rect2(seat - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, Color(Makers.LAMP, 0.75 * burn * _arrow))
			Makers.draw(self, "lamp", Rect2(seat - Vector2.ONE * 9.0, Vector2.ONE * 18.0), Color(Color(0.60, 0.46, 0.40).lerp(Color(1.12, 1.08, 1.0), burn), _arrow))

	func _key(at: Vector2, height: float, light: float) -> void:
		var raw_key: Variant = host.shown_key() if host.has_method("shown_key") else host.get("key")
		var face: String = "" if raw_key == null else String(raw_key)
		if face == "":
			return
		var tint := Color(Makers.FLAP_INK.r * light, Makers.FLAP_INK.g * light, Makers.FLAP_INK.b * light)
		Keycap.draw(self, at, face, tint, height, Color("16191a"), Color("7d7a70"))
