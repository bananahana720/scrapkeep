extends Control

# How the ball is doing, on one round of steel: the arc round the heart is health, the plates
# bolted on outside it are armour, there or gone. With little left the arc turns brick red, the
# heart breaks and beats, steam blows from the seams, and the same arc is laid round the ball. Lit
# red is never used here: that light means a blow is coming.

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const FACE := preload("res://assets/ui/signs/gauge_face.svg")

const FACE_SIZE := Vector2(162.0, 162.0)
const EXTENT := 182.0
const LOW_HEALTH := 0.25
const TOP := -PI * 0.5
const ARC_R := 49.0
const ARC_W := 17.0
# The last of the health is still a mark one can see.
const LEAST := 0.02
const HEART_W := 47.0
const PLATES := 6
const PLATE_IN := 70.0
const PLATE_OUT := 88.0
const PLATE_GAP := 0.07
# What a hit took stays a moment, dim, then runs down after the rest.
const FOLLOW := 14.0
const STILL := 0.002
const TRAIL_HOLD := 0.45
const TRAIL_SPEED := 1.6
# Two thumps and a rest.
const BEAT_S := 1.0
const GROW := 0.08
const SPLIT := Vector2(0.10, 0.08)
# Where a seam blows: its angle and its strength.
const JETS := [Vector2(-1.12, 1.0), Vector2(-2.2, 0.85), Vector2(-0.3, 0.65)]
const PUFFS := 4
const PUFF_S := 1.1
const STEAM_FROM := 82.0
const STEAM_REACH := 40.0
const RING_REACH := 1.5
const RING_MIN := 46.0

var _whole := _heart()
var _halves := _broken(_whole)

var fraction := -1.0
var cap := 1.0
var armour := -1.0
var _shown := 0.0
var _trail := 0.0
var _trail_wait := 0.0
var _clock := 0.0
var _had_armour := false
# Where the ball is in the picture, and how wide it looks: only wanted while health is low.
var _ball := Vector2.INF
var _ball_px := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(EXTENT, EXTENT)
	size = custom_minimum_size


func set_health(current: float, available: float, held: float) -> void:
	# Read against the whole hull; the part a held hull cannot reach is blanked off.
	var full := maxf(1.0, available + held)
	var share := clampf(current / full, 0.0, 1.0)
	var top := clampf(available / full, 0.0, 1.0)
	if share == fraction and top == cap:
		return
	if fraction < 0.0:
		_shown = share
		_trail = share
	elif share < fraction:
		_trail = maxf(_trail, _shown)
		_trail_wait = TRAIL_HOLD
	fraction = share
	cap = top
	queue_redraw()


# Below zero: this run knows no armour.
func set_armour(share: float) -> void:
	if share == armour:
		return
	armour = share
	_had_armour = _had_armour or share > 0.0
	queue_redraw()


func clear() -> void:
	fraction = -1.0
	armour = -1.0
	cap = 1.0
	_trail_wait = 0.0
	_had_armour = false
	queue_redraw()


func low() -> bool:
	return fraction >= 0.0 and fraction <= LOW_HEALTH


# The plates still bolted on. The last one goes with the last of the armour.
func plates_on() -> int:
	return ceili(clampf(armour, 0.0, 1.0) * PLATES - 0.01)


# The places for plates, bare ones too. Who never had armour in this run sees none of them.
func beds() -> int:
	return PLATES if _had_armour and armour >= 0.0 else 0


func arc_color() -> Color:
	return Palette.BRICK if low() else Palette.LEDGER_CREAM


func follow(cam: Camera3D, ball: Vector3, radius: float) -> void:
	if not low() or cam == null or cam.is_position_behind(ball):
		_ball = Vector2.INF
		return
	_ball = cam.unproject_position(ball)
	_ball_px = _ball.distance_to(cam.unproject_position(ball + cam.global_basis.x * radius))
	queue_redraw()


func drawn_marks() -> bool:
	return visible and fraction >= 0.0


func _process(delta: float) -> void:
	if fraction < 0.0:
		return
	_clock += delta
	var moving := _shown != fraction or _trail > _shown
	if not moving and not (low() and not UiTokens.reduced_motion):
		return
	_shown = lerpf(fraction, _shown, exp(-FOLLOW * delta))
	if absf(_shown - fraction) < STILL:
		_shown = fraction
	_trail_wait = maxf(0.0, _trail_wait - delta)
	if _trail_wait <= 0.0:
		_trail = move_toward(_trail, _shown, delta * TRAIL_SPEED)
	_trail = maxf(_trail, _shown)
	queue_redraw()


# 0 at rest, 1 at the height of a thump.
func beat() -> float:
	if not low() or UiTokens.reduced_motion:
		return 0.0
	var at := fmod(_clock, BEAT_S) / BEAT_S
	return maxf(_thump(at, 0.0), 0.7 * _thump(at, 0.26))


static func _thump(at: float, from: float) -> float:
	var t := (at - from) / 0.24
	return sin(PI * t) if t > 0.0 and t < 1.0 else 0.0


# Every puff of steam as (x, y, radius), from the middle of the gauge. Empty while all is well.
func steam() -> PackedVector3Array:
	var out := PackedVector3Array()
	if not low():
		return out
	var run := 0.0 if UiTokens.reduced_motion else _clock / PUFF_S
	for jet: Vector2 in JETS:
		var way := Vector2.from_angle(jet.x)
		for k in PUFFS:
			var t := fposmod(run + (k + 0.6) / PUFFS + jet.y, 1.0)
			var at := way * (STEAM_FROM + STEAM_REACH * t * jet.y) + way.orthogonal() * sin(k * 2.1) * 4.0 * t
			out.append(Vector3(at.x, at.y, lerpf(5.0, 13.0, t) * jet.y * (1.0 - smoothstep(0.7, 1.0, t))))
	return out


func _draw() -> void:
	if fraction < 0.0:
		return
	var mid := size * 0.5
	if low() and _ball.is_finite():
		_draw_round_ball()
	draw_set_transform(mid, 0.0, Vector2.ONE * (1.0 + GROW * beat()))
	_draw_steam()
	_draw_plates()
	draw_texture_rect(FACE, Rect2(-FACE_SIZE * 0.5, FACE_SIZE), false)
	draw_arc(Vector2.ZERO, ARC_R, 0.0, TAU, 96, Palette.CABLE, ARC_W, true)
	if _trail > _shown + 0.01:
		_draw_share(_trail, Color(Palette.LEDGER_CREAM, 0.34))
	if fraction > 0.0:
		_draw_share(maxf(_shown, LEAST), arc_color())
	if cap < 1.0:
		_draw_held()
	_draw_heart()
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_share(share: float, color: Color) -> void:
	draw_arc(Vector2.ZERO, ARC_R, TOP, TOP + TAU * minf(share, 1.0), 96, color, ARC_W, true)


func _draw_heart() -> void:
	if not low():
		_fill(_whole, Palette.LEDGER_CREAM)
		return
	var lean := SPLIT.x + SPLIT.y * beat()
	var foot := Vector2(0.0, HEART_W * 0.47)
	for i in _halves.size():
		var turn := Transform2D(0.0, foot) * Transform2D(-lean if i == 0 else lean, Vector2.ZERO) * Transform2D(0.0, -foot)
		_fill(turn * (_halves[i] as PackedVector2Array), Palette.BRICK, Palette.LEDGER_CREAM, 2.0)


# The same arc, laid round the ball while there is little left: nobody looks at a corner then.
func _draw_round_ball() -> void:
	var at := get_global_transform_with_canvas().affine_inverse() * _ball
	var r := maxf(_ball_px * RING_REACH, RING_MIN)
	draw_arc(at, r, 0.0, TAU, 64, Color(UiTokens.INK, 0.6), 11.0, true)
	draw_arc(at, r, TOP, TOP + TAU * maxf(_shown, LEAST), 32, arc_color(), 7.0, true)


# The part a held hull cannot reach: blanked off, with the pin that stops the arc.
func _draw_held() -> void:
	var from := TOP + TAU * cap
	draw_arc(Vector2.ZERO, ARC_R, from, TOP + TAU, 48, UiTokens.INK, ARC_W + 1.0, true)
	var out := Vector2.from_angle(from)
	draw_line(out * (ARC_R - ARC_W * 0.5), out * (ARC_R + ARC_W * 0.5), Palette.LEDGER_CREAM, 4.0, true)


# All the dark edges first, so the puffs of one jet read as one cloud on any ground.
func _draw_steam() -> void:
	var puffs := steam()
	for p in puffs:
		if p.z > 1.0:
			draw_circle(Vector2(p.x, p.y), p.z + 2.5, UiTokens.INK, true, -1.0, true)
	for p in puffs:
		if p.z > 1.0:
			draw_circle(Vector2(p.x, p.y), p.z, Palette.LEDGER_CREAM, true, -1.0, true)


func _draw_plates() -> void:
	var step := TAU / PLATES
	var on := plates_on()
	for i in beds():
		var a := TOP + step * (i + 0.5)
		var half := step * 0.5 - PLATE_GAP
		var there := i < on
		_fill(_plate(a, half + 0.03, PLATE_IN - 2.0, PLATE_OUT + 2.0), UiTokens.INK if there else Color(UiTokens.STEEL_FILL, 0.5))
		if there:
			_fill(_plate(a, half, PLATE_IN, PLATE_OUT), Palette.STEEL)
			_fill(_plate(a, half - 0.02, PLATE_OUT - 6.0, PLATE_OUT - 1.0), Palette.STEEL.lightened(0.35))
		else:
			_line(_plate(a, half + 0.01, PLATE_IN, PLATE_OUT), UiTokens.STEEL_FILL, 4.0)
			_line(_plate(a, half - 0.02, PLATE_IN + 2.5, PLATE_OUT - 2.5), Color(Palette.STEEL, 0.6), 1.2)
		for side: float in [-1.0, 1.0]:
			var bolt := Vector2.from_angle(a + side * (half - 0.12)) * 79.0
			draw_circle(bolt, 4.0, UiTokens.STEEL_FILL, true, -1.0, true)
			if there:
				draw_circle(bolt, 2.2, Palette.LEDGER_CREAM, true, -1.0, true)


func _fill(shape: PackedVector2Array, fill: Color, edge := Color.TRANSPARENT, w := 0.0) -> void:
	draw_colored_polygon(shape, fill)
	_line(shape, edge if w > 0.0 else fill, maxf(w, 1.2))


func _line(shape: PackedVector2Array, color: Color, w: float) -> void:
	var ring := shape.duplicate()
	ring.append(shape[0])
	draw_polyline(ring, color, w, true)


static func _plate(a: float, half: float, inner: float, outer: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		out.append(Vector2.from_angle(a - half + half * i / 4.0) * outer)
	for i in 9:
		out.append(Vector2.from_angle(a + half - half * i / 4.0) * inner)
	return out


static func _heart() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 72:
		var t := TAU * i / 72.0
		var p := Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.5)
		out.append(p * HEART_W / 32.0 + Vector2.DOWN)
	return out


# The heart split by a jagged crack from its notch to its point: the left half, then the right.
static func _broken(heart: PackedVector2Array) -> Array:
	var unit := HEART_W / 32.0
	var crack := PackedVector2Array([Vector2(0, -20), Vector2(0, -8), Vector2(-4, -4), Vector2(3.4, 0.5), Vector2(-3, 5), Vector2(1.5, 9), Vector2(0, 20)])
	var out: Array = []
	for side: float in [-1.0, 1.0]:
		var half := PackedVector2Array([Vector2(40.0 * side, -20.0) * unit])
		for p in crack:
			half.append(p * unit + Vector2.DOWN)
		half.append(Vector2(40.0 * side, 20.0) * unit)
		out.append(Geometry2D.intersect_polygons(heart, half)[0])
	return out
