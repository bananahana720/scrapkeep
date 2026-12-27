extends Control

# Why the last try at a Warden came to nothing: a small steel sign beside it for a moment, with a picture and two or
# three words. A Warden that knows its misses names them (last_miss), all others show none. It never lies on the ball,
# on the machine, on another sign or on a red warning. It stands still while it is read, steps aside once one of them
# comes under it, and goes when there is no room left or a blow has counted.

const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const WAVE := preload("res://assets/ui/signs/ways/wave.svg")
const WORDS := {"early": "Too early", "late": "Too late", "slow": "Too slow", "off": "Missed the wave", "stay": "Stay on the wave", "past": "Past the drum", "side": "Wrong side"}
const SHOWN_S := 2.0
const FADE_S := 0.15
const BOX := Vector2(232.0, 66.0)
const ICON := 50.0
const PAD := 9.0
const FONT := UiTokens.LABEL
const GAP := 14.0
const EDGE := 24.0
# How long it keeps a place at least, so that it never flickers between two.
const STAY_S := 0.4
# Right at the drum there is no room beside it. The word waits this long for some.
const WAIT_S := 1.0
const LINE := 3.4

var why := ""
var _told := 0
var _warden: Node3D
var _age := SHOWN_S
var _here := 0.0
var _waits := 0.0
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
# `taken` gives the places of the other signs, `warned` says whether a place lies on a red warning.
func step(delta: float, warden: Node3D, machine: Rect2, ball: Rect2, taken: Callable, warned: Callable) -> void:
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
		if miss["why"] == "":
			_leave()
		elif _here >= STAY_S:
			var others: Array[Rect2] = taken.call()
			if _covered([machine, ball] + others) or warned.call(_at.grow(-GAP)):
				_put(_place(machine, ball, others, warned))
		queue_redraw()
	_waits -= delta
	if int(miss["told"]) != _told:
		_told = int(miss["told"])
		_leave()
		_waits = WAIT_S
	if _waits <= 0.0 or not WORDS.has(miss["why"]):
		return
	var place := _place(machine, ball, taken.call(), warned)
	if place.has_area():
		why = miss["why"]
		_waits = 0.0
		_age = 0.0
		_put(place)


func clear() -> void:
	_leave()


func _leave() -> void:
	_waits = 0.0
	if shown():
		_age = SHOWN_S
		queue_redraw()


func _put(place: Rect2) -> void:
	_here = 0.0
	if place.has_area():
		_at = place
		queue_redraw()
	else:
		_leave()


# Something has come GAP deep under it: a touch is no reason to jump.
func _covered(things: Array) -> bool:
	return things.any(func(thing: Rect2) -> bool: return thing.has_area() and thing.intersects(_at.grow(-GAP)))


# Beside the machine, or beside the ball when the machine is out of the picture. No free place, no sign.
func _place(machine: Rect2, ball: Rect2, taken: Array[Rect2], warned: Callable) -> Rect2:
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
			if not blocked.any(func(thing: Rect2) -> bool: return thing.has_area() and thing.intersects(box)) and not warned.call(box):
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
		"stay":
			_on_top(icon, ink)
		"past":
			_under(icon, ink)
		"side":
			_round(icon, ink)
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


# The ball right on the crest.
func _on_top(box: Rect2, ink: Color) -> void:
	draw_texture_rect(WAVE, Rect2(box.position + Vector2(6.0, 14.0), Vector2.ONE * 38.0), false, Color(1.0, 1.0, 1.0, ink.a))
	draw_circle(box.position + Vector2(21.0, 9.0), 8.0, ink, true, -1.0, true)


func _beside(box: Rect2, ink: Color) -> void:
	draw_texture_rect(WAVE, Rect2(box.position + Vector2(-2.0, 12.0), Vector2.ONE * 38.0), false, Color(1.0, 1.0, 1.0, ink.a))
	draw_circle(box.position + Vector2(42.0, 12.0), 7.0, ink, true, -1.0, true)


# The drum, and the way the ball went on under it.
func _under(box: Rect2, ink: Color) -> void:
	var drum := box.get_center() + Vector2(0.0, -9.0)
	draw_arc(drum, 12.0, 0.0, TAU, 32, ink, LINE, true)
	draw_circle(drum, 4.0, ink, true, -1.0, true)
	var y := box.end.y - 9.0
	var tip := Vector2(box.end.x - 5.0, y)
	draw_line(Vector2(box.position.x + 14.0, y), tip, ink, LINE, true)
	draw_polyline(PackedVector2Array([tip + Vector2(-7.0, -7.0), tip, tip + Vector2(-7.0, 7.0)]), ink, LINE, true)
	draw_circle(Vector2(box.position.x + 9.0, y), 6.0, ink, true, -1.0, true)


# The drum with its shutters down, and the way round it to the other end.
func _round(box: Rect2, ink: Color) -> void:
	var drum := Rect2(box.position + Vector2(15.0, 21.0), Vector2(22.0, 22.0))
	draw_rect(drum, ink, false, LINE)
	for i in 2:
		var x := drum.end.x - 6.0 * (i + 1)
		draw_line(Vector2(x, drum.position.y), Vector2(x, drum.end.y), ink, 2.4)
	var high := box.position.y + 9.0
	var tip := Vector2(box.position.x + 5.0, box.position.y + 34.0)
	draw_polyline(PackedVector2Array([Vector2(box.end.x - 4.0, box.position.y + 34.0), Vector2(box.end.x - 4.0, high), Vector2(tip.x, high), tip]), ink, LINE, true)
	draw_polyline(PackedVector2Array([tip + Vector2(-6.0, -8.0), tip, tip + Vector2(6.0, -8.0)]), ink, LINE, true)
