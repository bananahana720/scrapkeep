extends Control

# On the boss itself, at the place to hit. While it is guarded: a dark ring that closes in cream as
# the guard gives way. Open: a solid cream disc under two arrowheads, eaten away as the time runs
# out. How much of the boss is left stands on its plate and nowhere else.

const Palette := preload("res://src/core/palette.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const RADIUS_M := 1.5
const RADIUS := Vector2(20.0, 38.0)
const LIFT_M := 3.0
# A guard nobody has touched yet has nothing to say.
const SHOW := 0.04
const FADE_S := 0.2
const RIM := 6.0
const BOB_HZ := 1.2
# A ring that gave way to the ball comes back only once it stands this far clear of it.
const CLEAR := 14.0

var _at := Vector2.ZERO
var _r := RADIUS.x
var _guard := 0.0
var _open := 0.0
var _there := 0.0
var _waiting := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func open() -> bool:
	return _open > 0.0


func shown() -> bool:
	return _there > 0.0


# Where the mark stands and how far it reaches.
func spot() -> Vector3:
	return Vector3(_at.x, _at.y, _r + RIM)


# The room the open mark takes, arrowheads and their bob included. Empty while it is not open.
func mark_box() -> Rect2:
	if not shown() or not open():
		return Rect2()
	var up := _r * 2.1 + 24.0
	return Rect2(_at - Vector2(_r + RIM, up), Vector2((_r + RIM) * 2.0, up + _r + RIM))


# A plate that would lie across the mark stands on top of it.
static func over_mark(plate: Rect2, mark: Rect2) -> Rect2:
	if mark.has_area() and plate.intersects(mark):
		plate.position.y = mark.position.y - plate.size.y
	return plate


# `guard` is how far the guard is broken, `left` the share of its open time still to run. Nothing
# here may cover the ball (`ball`, its box on screen): the guard ring waits, for the plate says the
# same, and the open mark slides until it stands clear.
func step(delta: float, body: Node3D, cam: Camera3D, guard: float, left: float, ball := Rect2()) -> void:
	var wanted := false
	if is_instance_valid(body) and cam != null and (left > 0.0 or guard > SHOW):
		var place := spot_of(body)
		if not cam.is_position_behind(place):
			_at = cam.unproject_position(place)
			_r = clampf(cam.unproject_position(place + cam.global_basis.x * RADIUS_M).distance_to(_at), RADIUS.x, RADIUS.y)
			var apart := _at.distance_to(ball.get_center()) - ball.size.x * 0.5 - _r - RIM
			_waiting = ball.has_area() and left <= 0.0 and apart < (CLEAR if _waiting else 0.0)
			if ball.has_area() and left > 0.0 and apart < 0.0:
				_at = clear_of(_at, ball.get_center(), ball.size.x * 0.5 + _r + RIM)
			wanted = get_viewport_rect().has_point(_at) and not _waiting
			_guard = guard
			_open = left
	var was := _there
	_there = move_toward(_there, 1.0 if wanted else 0.0, delta / FADE_S)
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
	if body.has_method("family_point_at"):
		var at: Vector3 = body.family_point_at()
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
	draw_here(self, _at, _r, _there, _open)


# "Hit this now": the one shape for it, on a boss as on anything else a fight wants struck.
# `left` is the share of its time still to run.
static func draw_here(canvas: CanvasItem, at: Vector2, r: float, there: float, left := 1.0) -> void:
	var cream := Color(Palette.LEDGER_CREAM, there)
	canvas.draw_circle(at, r + 4.0, Color(UiTokens.STEEL_FILL, 0.85 * there), true, -1.0, true)
	var points := PackedVector2Array([at])
	var steps := maxi(2, ceili(left * 40.0))
	for i in steps + 1:
		points.append(at + Vector2.from_angle(-PI * 0.5 - TAU * left * i / steps) * r)
	if left >= 0.999:
		canvas.draw_circle(at, r, cream, true, -1.0, true)
	else:
		canvas.draw_colored_polygon(points, cream)
	var bob := 0.0 if UiTokens.reduced_motion else 4.0 * sin(SimClock.display_msec() * 0.001 * TAU * BOB_HZ)
	for i in 2:
		var tip := at - Vector2(0.0, r + 12.0 + bob + i * r * 0.55)
		var half := r * 0.7
		var line := PackedVector2Array([tip + Vector2(-half, -half * 0.7), tip, tip + Vector2(half, -half * 0.7)])
		canvas.draw_polyline(line, Color(UiDraw.OUTLINE, 0.8 * there), 13.0, true)
		canvas.draw_polyline(line, cream, 8.0, true)
