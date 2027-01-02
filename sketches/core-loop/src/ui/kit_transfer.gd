extends Control

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Makers := preload("res://src/ui/makers.gd")


# The picture leaves its poster, drops into the ball, and turns up at its place in the display.
const DURATION := 0.46
const IN_BALL := 0.52
const BALL_SIDE := 56.0
const HOP := 70.0
const OUT_OF_BALL := Vector2(0.0, -120.0)

var _from := Rect2()
var _target := Rect2()
var ball := Vector2.ZERO
var _mark: Texture2D
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func launch(card: Control, emblem: Dictionary, destination: Rect2, at := Vector2.INF) -> float:
	var local := get_global_transform_with_canvas().affine_inverse()
	var picture: Rect2 = emblem.rect
	_from = local * card.get_global_transform_with_canvas() * picture
	_target = local * destination if destination.has_area() else Rect2()
	ball = Vector2(size.x * 0.5, size.y * 0.72)
	follow(at)
	_mark = emblem.texture
	show()
	advance(0.0)
	# Before the HUD has sockets, the ball keeps it.
	return DURATION if _target.has_area() else DURATION * IN_BALL


# The ball rolls on while the picture falls: it lands where the ball is now, or was last seen.
func follow(at: Vector2) -> void:
	if at.is_finite():
		ball = get_global_transform_with_canvas().affine_inverse() * at


func advance(progress: float) -> void:
	_t = progress if _target.has_area() else progress * IN_BALL
	if progress >= 1.0:
		hide()
	else:
		queue_redraw()


func _draw() -> void:
	if _t < IN_BALL:
		var u := _t / IN_BALL
		var fall := u * u * (2.2 - 1.2 * u)
		var from := _from.get_center()
		var hop := Vector2.UP * HOP * sin(minf(1.0, u * 1.6) * PI) * (1.0 - u)
		_thing(from.lerp(ball, fall) + hop, lerpf(minf(_from.size.x, _from.size.y), BALL_SIDE, fall), 0.9 * u * signf(ball.x - from.x))
		return
	var ring := (_t - IN_BALL) / (1.0 - IN_BALL)
	if ring < 1.0:
		draw_arc(ball, 34.0 + 90.0 * ring, 0.0, TAU, 48, Color(Makers.FLAP_INK, FlashGuard.info(0.8 * (1.0 - ring))), 5.0 * (1.0 - ring) + 1.0, true)
	if _target.has_area():
		var u := smoothstep(0.0, 1.0, ring)
		var to := _target.get_center()
		_thing(ball.bezier_interpolate(ball + OUT_OF_BALL, to + OUT_OF_BALL, to, u), lerpf(BALL_SIDE, _target.size.y, u), 0.0)


func _thing(at: Vector2, side: float, turn: float) -> void:
	draw_set_transform(at, turn, Vector2.ONE)
	draw_texture_rect(_mark, Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side), false)
	draw_set_transform(Vector2.ZERO)
