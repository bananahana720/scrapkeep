extends Node2D

# The companion's rescue, where the player looks: its life ring flies from the display to the ball, stands round it for a
# moment and is gone. Where the lamps of the hull stand on the ball it clears at once: that is when they are looked at.
# It only shows what happened and touches neither ball nor camera.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const CompanionMark := preload("res://src/ui/instruments/companion_mark.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const FLY_S := 0.24
const GOES_S := 0.62
const GONE_S := 0.80
# The ball looks out through the ring: the side of its picture for every pixel of ball.
const ROUND := 1.72
const ARC := 0.22
const SPIN := 5.0
const SETTLE := 0.14
# The arc in front of the lamps (ball_look.gd RAIL_AT): its middle, half of it and its soft ends, in degrees, 0 is
# right and 90 down. It clears this long after the ring has arrived.
const LAMPS_AT := 164.0
const LAMPS_HALF := 46.0
const LAMPS_SOFT := 16.0
const CLEARS_S := 0.10
const PIECES := 48
# The hole and the rim in the picture, as shares of its side.
const HOLE := 0.25
const RIM := 0.5
# The ball's place on the screen is known when the camera has had its last word (ball_look.gd).
const AFTER_LENS := 120

# Where the ball is on the screen now.
var ball_box := Callable()
var _since := INF
var _from := Vector2.ZERO
var _from_side := 0.0
var _cleared := 0.0


func _init() -> void:
	process_priority = AFTER_LENS
	material = Kit.lit()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false
	set_process(false)


func throw(from: Vector2, side: float) -> void:
	_from = from
	_from_side = side
	_since = FLY_S if UiTokens.reduced_motion else 0.0
	_cleared = 0.0
	queue_redraw()
	visible = true
	set_process(true)
	_place()


func clear() -> void:
	_since = INF
	visible = false
	set_process(false)


func showing() -> bool:
	return visible


# It has reached the ball.
func stands() -> bool:
	return visible and _since >= FLY_S


# How much of the ring is left at an angle of the screen, 0 is right and 90 is down.
func seen_at(degrees: float) -> float:
	var off := absf(wrapf(degrees - LAMPS_AT, -180.0, 180.0))
	return 1.0 - _cleared * (1.0 - smoothstep(LAMPS_HALF, LAMPS_HALF + LAMPS_SOFT, off))


func _process(delta: float) -> void:
	_since += delta
	if _since >= GONE_S:
		clear()
		return
	_place()


func _place() -> void:
	var ball: Rect2 = ball_box.call()
	if not ball.has_area():
		modulate.a = 0.0
		return
	var way := smoothstep(0.0, 1.0, clampf(_since / FLY_S, 0.0, 1.0))
	var to := ball.get_center()
	position = _from.lerp(to, way) + Vector2.UP * sin(way * PI) * ARC * _from.distance_to(to)
	rotation = (way - 1.0) * SPIN
	var side := lerpf(_from_side, ball.size.x * ROUND, way)
	if not UiTokens.reduced_motion:
		var stood := maxf(0.0, _since - FLY_S)
		side *= 1.0 + (SETTLE * exp(-9.0 * stood) * cos(26.0 * stood) if way >= 1.0 else SETTLE * way)
	# Drawn at the size of one pixel and scaled, so it is drawn anew only while it clears the lamps.
	var cleared := clampf((_since - FLY_S) / CLEARS_S, 0.0, 1.0)
	if cleared != _cleared:
		_cleared = cleared
		queue_redraw()
	scale = Vector2.ONE * side
	modulate.a = 1.0 - smoothstep(GOES_S, GONE_S, _since)


func _draw() -> void:
	var tex := Kit.texture("buoy")
	for i in PIECES:
		var points := PackedVector2Array()
		var inks := PackedColorArray()
		var places := PackedVector2Array()
		for corner: Vector2 in [Vector2(i, HOLE), Vector2(i, RIM), Vector2(i + 1, RIM), Vector2(i + 1, HOLE)]:
			var turn := TAU * corner.x / PIECES
			var at := Vector2.from_angle(turn) * corner.y
			points.append(at)
			# The first of the four pictures in the sheet; the shader finds the others from there.
			places.append((at + Vector2.ONE * 0.5) * 0.5)
			inks.append(Color(CompanionMark.RING_GLOW, CompanionMark.RING_BRIGHT, 0.0, seen_at(rad_to_deg(turn))))
		draw_primitive(points, inks, places, tex)
