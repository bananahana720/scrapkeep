extends Control

# Why the last try at a Warden came to nothing: a small steel sign beside it for a moment, with a picture and two or
# three words. A Warden that knows its misses names them (last_miss), all others show none. It never lies on the ball,
# on the machine or on another sign. It stands still while it is read, and steps aside once the ball or the machine
# comes under it.

const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const WAVE := preload("res://assets/ui/signs/ways/wave.svg")
const WORDS := {"early": "Too early", "late": "Too late", "slow": "Too slow", "off": "Off the wave"}
const SHOWN_S := 2.0
const FADE_S := 0.15
const BOX := Vector2(208.0, 66.0)
const ICON := 50.0
const PAD := 9.0
const FONT := UiTokens.LABEL
const GAP := 14.0
const EDGE := 24.0
# How long it keeps a place at least, so that it never flickers between two.
const STAY_S := 0.4
const LINE := 3.4

var why := ""
var _told := 0
var _warden: Node3D
var _age := SHOWN_S
var _here := 0.0
var _at := Rect2()


func _init() -> void:
	name = "MissSign"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func shown() -> bool:
	return _age < SHOWN_S


func rect() -> Rect2:
	return _at if shown() else Rect2()


func drawn_words() -> PackedStringArray:
	return PackedStringArray([WORDS[why]]) if shown() else PackedStringArray()


# Once a frame while the game is played. `machine` is where the Warden is drawn, empty when it is not in the picture.
func step(delta: float, warden: Node3D, machine: Rect2, ball: Rect2, taken: Callable) -> void:
	var driver = warden.get("mount_driver") if warden != null else null
	var miss: Dictionary = driver.last_miss() if driver != null and driver.has_method("last_miss") else {}
	if warden != _warden or miss.is_empty():
		_warden = warden
		_told = int(miss.get("told", 0))
		_leave()
		return
	if shown():
		_age += delta
		_here += delta
		if _here >= STAY_S and _covers(machine, ball):
			var aside := _place(machine, ball, taken.call())
			if aside.has_area():
				_at = aside
				_here = 0.0
		queue_redraw()
	if int(miss["told"]) == _told:
		return
	_told = int(miss["told"])
	if not WORDS.has(miss["why"]):
		return
	why = miss["why"]
	_at = _place(machine, ball, taken.call())
	_here = 0.0
	_age = 0.0 if _at.has_area() else SHOWN_S
	queue_redraw()


func clear() -> void:
	_leave()


func _leave() -> void:
	if shown():
		_age = SHOWN_S
		queue_redraw()


# Put GAP away from both, it moves only once one has come as far under it: a touch is no reason to jump.
func _covers(machine: Rect2, ball: Rect2) -> bool:
	return _at.grow(-GAP).intersects(machine) or _at.grow(-GAP).intersects(ball)


# Beside the machine, or beside the ball when the machine is out of the picture. No free place, no sign.
func _place(machine: Rect2, ball: Rect2, taken: Array[Rect2]) -> Rect2:
	var room := Rect2(Vector2.ZERO, size).grow(-EDGE)
	var blocked: Array[Rect2] = taken.duplicate()
	blocked.append_array([machine, ball])
	for by: Rect2 in [machine, ball]:
		if not by.has_area():
			continue
		var middle := by.get_center()
		var out := by.size * 0.5 + BOX * 0.5 + Vector2.ONE * GAP
		for way: Vector2 in [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var centre := (middle + way * out).clamp(room.position + BOX * 0.5, room.end - BOX * 0.5)
			var box := Rect2((centre - BOX * 0.5).round(), BOX)
			if not blocked.any(func(thing: Rect2) -> bool: return thing.has_area() and thing.intersects(box)):
				return box
	return Rect2()


func _draw() -> void:
	if not shown():
		return
	var there := smoothstep(0.0, FADE_S, _age) * (1.0 - smoothstep(SHOWN_S - FADE_S, SHOWN_S, _age))
	UiDraw.steel_plate(self, _at, there)
	var ink := Color(UiTokens.STEEL_HAND.ink, there)
	var icon := Rect2(_at.position + Vector2(PAD, (BOX.y - ICON) * 0.5), Vector2.ONE * ICON)
	match why:
		"early":
			_lamps(icon, ink)
		"late":
			_shut_gate(icon, ink)
		"slow":
			_faster(icon, ink)
		"off":
			_beside(icon, ink)
	var font := UiFonts.bold()
	var from := icon.end.x + PAD
	var line := _at.get_center().y + (font.get_ascent(FONT) - font.get_descent(FONT)) * 0.5
	draw_string(font, Vector2(from, line), WORDS[why], HORIZONTAL_ALIGNMENT_CENTER, _at.end.x - PAD - from, FONT, ink)


# The gate's count: one of three lamps is out, two still burn.
func _lamps(box: Rect2, ink: Color) -> void:
	for i in 3:
		var at := box.get_center() + Vector2((i - 1) * 17.0, 0.0)
		if i == 0:
			draw_arc(at, 5.6, 0.0, TAU, 24, ink, 2.4, true)
		else:
			draw_circle(at, 7.0, ink, true, -1.0, true)


# The slats are down.
func _shut_gate(box: Rect2, ink: Color) -> void:
	var gate := box.grow(-6.0)
	draw_rect(gate, ink, false, LINE)
	for i in 3:
		var y := gate.position.y + gate.size.y * (i + 1) / 4.0
		draw_line(Vector2(gate.position.x, y), Vector2(gate.end.x, y), ink, LINE)


func _faster(box: Rect2, ink: Color) -> void:
	draw_circle(box.get_center() + Vector2(-13.0, 0.0), 9.0, ink, true, -1.0, true)
	for i in 2:
		var tip := box.get_center() + Vector2(10.0 + i * 11.0, 0.0)
		draw_polyline(PackedVector2Array([tip + Vector2(-8.0, -11.0), tip, tip + Vector2(-8.0, 11.0)]), ink, LINE, true)


func _beside(box: Rect2, ink: Color) -> void:
	draw_texture_rect(WAVE, Rect2(box.position + Vector2(-2.0, 12.0), Vector2.ONE * 38.0), false, Color(1.0, 1.0, 1.0, ink.a))
	draw_circle(box.position + Vector2(42.0, 12.0), 7.0, ink, true, -1.0, true)
