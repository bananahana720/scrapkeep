extends Node2D

# The companion's rescue, where the player looks: its life ring flies from the display to the ball, stands round it for a
# moment and is gone. It only shows what happened and touches neither ball nor camera.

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
# The ball's place on the screen is known when the camera has had its last word (ball_look.gd).
const AFTER_LENS := 120

# Where the ball is on the screen now.
var ball_box := Callable()
var _since := INF
var _from := Vector2.ZERO
var _from_side := 0.0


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
	# Drawn once at the size of one pixel and scaled, so nothing is drawn anew while it moves.
	scale = Vector2.ONE * side
	modulate.a = 1.0 - smoothstep(GOES_S, GONE_S, _since)


func _draw() -> void:
	CompanionMark.draw_ring(self, 1.0)
