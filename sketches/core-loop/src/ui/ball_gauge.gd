extends Control

# How the ball is doing, on one boiler gauge: the needle is health, the plates bolted round the
# rim are armour. In the painted red part of the dial the needle trembles, and the same dial is
# laid round the ball in cream. Lit red is never used here: that light means a blow is coming.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const FACE := preload("res://assets/ui/signs/gauge_face.svg")
const NEEDLE := preload("res://assets/ui/signs/gauge_needle.svg")

const FACE_SIZE := Vector2(162.0, 162.0)
const NEEDLE_SIZE := Vector2(27.0, 135.0)
const RADIUS := 69.8
const PLATE_RADIUS := 78.2
const EXTENT := 174.0
# Dial angles, clockwise from straight up.
const EMPTY := deg_to_rad(-126.0)
const FULL := deg_to_rad(126.0)
const LOW_HEALTH := 0.25
const PLATES := 5
const PLATE_GAP := deg_to_rad(3.4)
# The needle is a weight on a spring: it runs past a hard change once and settles.
const STIFF := 150.0
const DAMP := 15.0
const STEP := 1.0 / 240.0
const STILL := 0.0004
# The dim second needle stays where the first one was, then follows it down.
const TRAIL_HOLD := 0.45
const TRAIL_SPEED := 1.6
# Steam under the needle: three uneven beats that never repeat within a second.
const TREMBLE := deg_to_rad(2.6)
const RING_REACH := 1.5
const RING_MIN := 46.0

var fraction := -1.0
var cap := 1.0
var armour := -1.0
var _needle := 0.0
var _speed := 0.0
var _trail := 0.0
var _trail_wait := 0.0
var _clock := 0.0
var _hit := 0.0
# Where the ball is in the picture, and how wide it looks: only wanted while health is low.
var _ball := Vector2.INF
var _ball_px := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EXTENT, EXTENT)
	size = custom_minimum_size


func set_health(current: float, available: float, held: float) -> void:
	# Read against the whole hull; a pin on the dial stops the needle where healing ends.
	var full := maxf(1.0, available + held)
	var share := clampf(current / full, 0.0, 1.0)
	var top := clampf(available / full, 0.0, 1.0)
	if share == fraction and top == cap:
		return
	if fraction < 0.0:
		_needle = share
		_trail = share
	elif share < fraction:
		_trail = maxf(_trail, _needle)
		_trail_wait = TRAIL_HOLD
		_hit = 1.0
	fraction = share
	cap = top
	queue_redraw()


func set_armour(share: float) -> void:
	if share != armour:
		armour = share
		queue_redraw()


func clear() -> void:
	fraction = -1.0
	armour = -1.0
	cap = 1.0
	_speed = 0.0
	_trail_wait = 0.0
	_hit = 0.0
	queue_redraw()


func low() -> bool:
	return fraction >= 0.0 and fraction <= LOW_HEALTH


func follow(cam: Camera3D, ball: Vector3, radius: float) -> void:
	if not low() or cam == null or cam.is_position_behind(ball):
		_ball = Vector2.INF
		return
	_ball = cam.unproject_position(ball)
	_ball_px = _ball.distance_to(cam.unproject_position(ball + cam.global_basis.x * radius))
	queue_redraw()


func needle_share() -> float:
	return _needle


func trail_share() -> float:
	return maxf(_trail, _needle)


func drawn_marks() -> bool:
	return visible and fraction >= 0.0


func _process(delta: float) -> void:
	if fraction < 0.0:
		return
	_clock += delta
	var moving := absf(_needle - fraction) > STILL or absf(_speed) > STILL or _trail > _needle + STILL
	if not moving and not (low() and not UiTokens.reduced_motion):
		return
	if UiTokens.reduced_motion:
		_needle = move_toward(_needle, fraction, delta * 2.0)
		_speed = 0.0
	else:
		var left := minf(delta, 0.1)
		while left > 0.0:
			var dt := minf(left, STEP)
			_speed += ((fraction - _needle) * STIFF - _speed * DAMP) * dt
			_needle += _speed * dt
			left -= dt
		_needle = clampf(_needle, -0.02, 1.02)
	_hit = maxf(0.0, _hit - delta * 3.0)
	_trail_wait = maxf(0.0, _trail_wait - delta)
	if _trail_wait <= 0.0:
		_trail = move_toward(_trail, _needle, delta * TRAIL_SPEED)
	queue_redraw()


func _draw() -> void:
	if fraction < 0.0:
		return
	var mid := size * 0.5
	draw_texture_rect(FACE, Rect2(mid - FACE_SIZE * 0.5, FACE_SIZE), false)
	if armour >= 0.0:
		_draw_plates(mid)
	if low() and _ball.is_finite():
		_draw_round_ball()
	if cap < 1.0:
		_draw_held(mid)
	if _trail > _needle + 0.01:
		_draw_needle(mid, _trail, Color(Palette.LEDGER_CREAM, 0.34))
	_draw_needle(mid + Vector2(1.5, 3.0), _needle, Color(0.0, 0.0, 0.0, 0.45))
	_draw_needle(mid, _needle, Palette.LEDGER_CREAM)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# The same dial, laid round the ball while there is little left: nobody looks at a corner then.
func _draw_round_ball() -> void:
	var at := get_global_transform_with_canvas().affine_inverse() * _ball
	var r := maxf(_ball_px * RING_REACH, RING_MIN)
	var from := EMPTY - PI * 0.5
	draw_arc(at, r, from, FULL - PI * 0.5, 48, Color(UiTokens.INK, 0.5), 9.0, true)
	draw_arc(at, r, from, FULL - PI * 0.5, 48, Color(Palette.LEDGER_CREAM, 0.25), 2.0, true)
	draw_arc(at, r, from, lerpf(EMPTY, FULL, maxf(_needle, 0.02)) - PI * 0.5 + _tremble(), 24, Palette.LEDGER_CREAM, 6.0, true)


func _draw_needle(at: Vector2, share: float, color: Color) -> void:
	draw_set_transform(at, lerpf(EMPTY, FULL, share) + _tremble())
	draw_texture_rect(NEEDLE, Rect2(-NEEDLE_SIZE * 0.5, NEEDLE_SIZE), false, color)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _tremble() -> float:
	if not low() or UiTokens.reduced_motion:
		return 0.0
	return TREMBLE * (0.5 * sin(_clock * 41.0) + 0.3 * sin(_clock * 67.0 + 1.3) + 0.2 * sin(_clock * 23.0))


func _draw_plates(mid: Vector2) -> void:
	var span := (FULL - EMPTY) / PLATES
	for i in PLATES:
		var from := EMPTY + span * i + PLATE_GAP * 0.5 - PI * 0.5
		var to := from + span - PLATE_GAP
		draw_arc(mid, PLATE_RADIUS, from, to, 20, UiTokens.INK, 10.0, true)
		var on := clampf(armour * PLATES - i, 0.0, 1.0)
		if on < 1.0:
			draw_arc(mid, PLATE_RADIUS, from + 0.01, to - 0.01, 20, Color(Palette.LEDGER_CREAM, 0.22), 2.0, true)
		if on > 0.03:
			draw_arc(mid, PLATE_RADIUS, from + 0.01, lerpf(from + 0.01, to - 0.01, on), 20, Palette.LEDGER_CREAM, 6.0, true)


# The part of the dial a held hull cannot reach: blanked off, with the pin that stops the needle.
func _draw_held(mid: Vector2) -> void:
	var from := lerpf(EMPTY, FULL, cap) - PI * 0.5
	draw_arc(mid, RADIUS * 0.73, from, FULL - PI * 0.5 + 0.03, 24, UiTokens.INK, RADIUS * 0.22, true)
	var out := Vector2.from_angle(from)
	draw_line(mid + out * RADIUS * 0.6, mid + out * RADIUS * 0.86, Palette.LEDGER_CREAM, 4.0, true)
