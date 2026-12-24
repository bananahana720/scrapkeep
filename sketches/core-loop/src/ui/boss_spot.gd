extends Control

# On the boss itself, at the place to hit. While it is guarded: a dark ring that closes in cream as
# the guard gives way. Open: a thin cream ring under two arrowheads, whose line runs out with the
# time. A boss that has covered its top wears the cover on the ring, an eight-cornered plate, and the arrowheads
# point level into it from the ball's side. What is to be hit stays in view through it. How much of the boss is left stands on its plate and nowhere else.

const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const AFTER_LENS := 120
const RADIUS_M := 1.5
const RADIUS := Vector2(20.0, 38.0)
const LIFT_M := 3.0
# A guard nobody has touched yet has nothing to say.
const SHOW := 0.04
const FADE_S := 0.2
const RIM := 6.0
const BOB_HZ := 1.2
# The ring's line, as a share of its radius, and the dark edge on each side of it.
const LINE := 0.2
const LINE_EDGE := 2.5
# A ball this near fills the picture with the thing itself: the arrowheads alone mark it.
const NEAR_M := 8.0
const NEAR_RELEASE_M := 10.0
# A ring that gave way to the ball comes back only once it stands this far clear of it.
const CLEAR := 14.0
# The same for one that gave way to the words of a find.
const WORDS_CLEAR := 24.0

# Asks for this frame's step. The mark is placed last in the frame: before the camera has settled it would trail its boss.
var place := Callable()

var _at := Vector2.ZERO
var _r := RADIUS.x
var _guard := 0.0
var _open := 0.0
var _there := 0.0
# The words of the finds at the gates, as rectangles on the screen: the player chooses by them.
var find_words := Callable()
var _waiting := false
var _off_words := false
var _close := false
var _ring := 1.0
var _level := false
# The side of the mark the ball is on: 1 right of it, -1 left.
var _side := 1.0


func _init() -> void:
	process_priority = AFTER_LENS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if place.is_valid():
		place.call(delta)


func open() -> bool:
	return _open > 0.0


# Whether the mark asks for a blow from above. Its other form asks for one from the side.
func says_slam() -> bool:
	return shown() and open() and not _level


func shown() -> bool:
	return _there > 0.0


# Where the mark stands and how far it reaches.
func spot() -> Vector3:
	return Vector3(_at.x, _at.y, _r + RIM)


func ringed() -> bool:
	return shown() and open() and _ring > 0.0


# Near and far have their own limits, so a ball at the edge cannot make the ring flicker.
static func too_near(metres: float, was: bool) -> bool:
	return metres < (NEAR_RELEASE_M if was else NEAR_M)


# The room the open mark takes, arrowheads and their bob included. Empty while it is not open.
func mark_box() -> Rect2:
	return _room() if shown() and open() else Rect2()


func _room() -> Rect2:
	if _level and _open > 0.0:
		return Rect2(_at - Vector2(_heads(_r), _r * 1.8), Vector2(_heads(_r) * 2.0, _r * 2.8 + RIM))
	return room_of(_at, _r)


# How far the arrowheads reach from the middle of the mark, their bob included.
static func _heads(r: float) -> float:
	return r * 2.1 + 24.0


static func room_of(at: Vector2, r: float) -> Rect2:
	var up := _heads(r)
	return Rect2(at - Vector2(r + RIM, up), Vector2((r + RIM) * 2.0, up + r + RIM))


# A mark that has left the words comes back only once it stands well clear of them.
static func over_words(room: Rect2, words: Array[Rect2], was: bool) -> bool:
	var grown := room.grow(WORDS_CLEAR if was else 0.0)
	return words.any(func(rect: Rect2) -> bool: return rect.intersects(grown))


# A plate that would lie across the mark stands on top of it.
static func over_mark(plate: Rect2, mark: Rect2) -> Rect2:
	if mark.has_area() and plate.intersects(mark):
		plate.position.y = mark.position.y - plate.size.y
	return plate


# `guard` is how far the guard is broken, `left` the share of its open time still to run. Nothing
# here may cover the ball (`ball`, its box on screen): the guard ring waits, for the plate says the
# same, and the open mark slides until it stands clear.
func step(delta: float, body: Node3D, cam: Camera3D, guard: float, left: float, ball := Rect2(), ball_at := Vector3.INF) -> void:
	var wanted := false
	if is_instance_valid(body) and cam != null and (left > 0.0 or guard > SHOW):
		var point := spot_of(body)
		if not cam.is_position_behind(point):
			_at = cam.unproject_position(point)
			_r = clampf(cam.unproject_position(point + cam.global_basis.x * RADIUS_M).distance_to(_at), RADIUS.x, RADIUS.y)
			_level = left > 0.0 and body.has_method("strike_way") and body.strike_way() == "side"
			var aside := ball.get_center().x - _at.x
			if absf(aside) > _r * 0.5:
				_side = signf(aside)
			var reach := _heads(_r) if _level else _r + RIM
			var apart := _at.distance_to(ball.get_center()) - ball.size.x * 0.5 - reach
			_waiting = ball.has_area() and left <= 0.0 and apart < (CLEAR if _waiting else 0.0)
			if ball.has_area() and left > 0.0 and apart < 0.0:
				_at = clear_of(_at, ball.get_center(), ball.size.x * 0.5 + reach)
			_close = ball_at.is_finite() and too_near(ball_at.distance_to(point), _close)
			_off_words = find_words.is_valid() and over_words(_room(), find_words.call(), _off_words)
			wanted = get_viewport_rect().has_point(_at) and not _waiting and not _off_words
			_guard = guard
			_open = left
	var was := _there
	_there = move_toward(_there, 1.0 if wanted else 0.0, delta / FADE_S)
	_ring = move_toward(_ring, 0.0 if _close else 1.0, delta / FADE_S)
	if _there == 0.0:
		_open = 0.0
	if _there > 0.0 or was > 0.0:
		queue_redraw()


# Up past the ball, unless the boss is well below it: a boss straight behind must not make the
# mark hop from one side to the other.
static func clear_of(at: Vector2, middle: Vector2, room: float) -> Vector2:
	var across := minf(absf(at.x - middle.x), room)
	var up := sqrt(room * room - across * across)
	return Vector2(at.x, middle.y + (up if at.y > middle.y + room * 0.5 else -up))


static func spot_of(body: Node3D) -> Vector3:
	for point in ["strike_point_at", "family_point_at"]:
		if body.has_method(point):
			var at: Vector3 = body.call(point)
			if at.is_finite():
				return at
	return body.global_position + Vector3.UP * LIFT_M


func _draw() -> void:
	if _there <= 0.0:
		return
	var cream := Color(Palette.LEDGER_CREAM, _there)
	var dark := Color(UiTokens.STEEL_FILL, 0.85 * _there)
	if _open <= 0.0:
		draw_arc(_at, _r, 0.0, TAU, 40, dark, RIM + 5.0, true)
		draw_arc(_at, _r, -PI * 0.5, -PI * 0.5 + TAU * clampf(_guard, 0.0, 1.0), 40, cream, RIM, true)
		return
	if _level:
		_draw_ring(self, _at, _r, _there, _open, _ring)
		_draw_plate(_at - Vector2(0.0, _r * 1.05), _r * 0.66)
		_draw_heads(self, _at, _r, _there, Vector2(-_side, 0.0))
		return
	draw_here(self, _at, _r, _there, _open, _ring)


# The cover that lies on the machine's top: eight corners, and a bar across.
func _draw_plate(at: Vector2, r: float) -> void:
	var corners := PackedVector2Array()
	for i in 9:
		corners.append(at + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * r)
	draw_colored_polygon(corners.slice(0, 8), Color(UiTokens.STEEL_FILL, 0.95 * _there))
	draw_polyline(corners, Color(UiDraw.OUTLINE, 0.8 * _there), 10.0, true)
	draw_polyline(corners, Color(Palette.LEDGER_CREAM, _there), 5.0, true)
	draw_line(at - Vector2(r * 0.5, 0.0), at + Vector2(r * 0.5, 0.0), Color(Palette.LEDGER_CREAM, _there), 7.0, true)


# "Hit this now": the one shape for it, on a boss as on anything else a fight wants struck.
# `left` is the share of its time still to run, `ring` is 0 where the arrowheads alone are enough.
static func draw_here(canvas: CanvasItem, at: Vector2, r: float, there: float, left := 1.0, ring := 1.0) -> void:
	_draw_ring(canvas, at, r, there, left, ring)
	_draw_heads(canvas, at, r, there, Vector2.DOWN)


static func _draw_ring(canvas: CanvasItem, at: Vector2, r: float, there: float, left: float, ring: float) -> void:
	var cream := Color(Palette.LEDGER_CREAM, there)
	if ring > 0.0:
		var line_px := r * LINE
		canvas.draw_arc(at, r, 0.0, TAU, 48, Color(UiTokens.STEEL_FILL, 0.85 * there * ring), line_px + LINE_EDGE * 2.0, true)
		canvas.draw_arc(at, r, -PI * 0.5 - TAU * clampf(left, 0.0, 1.0), -PI * 0.5, 48, Color(cream, there * ring), line_px, true)


# Two arrowheads outside the ring that point into it along `way`.
static func _draw_heads(canvas: CanvasItem, at: Vector2, r: float, there: float, way: Vector2) -> void:
	var bob := 0.0 if UiTokens.reduced_motion else 4.0 * sin(SimClock.display_msec() * 0.001 * TAU * BOB_HZ)
	for i in 2:
		var tip := at - way * (r + 12.0 + bob + i * r * 0.55)
		var half := r * 0.7
		var back := tip - way * half * 0.7
		var line := PackedVector2Array([back + way.orthogonal() * half, tip, back - way.orthogonal() * half])
		canvas.draw_polyline(line, Color(UiDraw.OUTLINE, 0.8 * there), 13.0, true)
		canvas.draw_polyline(line, Color(Palette.LEDGER_CREAM, there), 8.0, true)
