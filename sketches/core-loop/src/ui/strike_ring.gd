extends Control

const Tuning := preload("res://src/movement/tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const ARC := Color("80faff")
const CORE := Color("fff3a6")
const INK := Color("132037")
const BOLT := [Vector2(3, -20), Vector2(13, -20), Vector2(3, -4), Vector2(12, -4),
	Vector2(-8, 21), Vector2(-3, 3), Vector2(-12, 3), Vector2(3, -20)]

var _radius := 0.0
var _left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func follow(cam: Camera3D, ball: Vector3, remaining: float) -> void:
	visible = remaining > 0.0 and cam != null and not cam.is_position_behind(ball)
	if not visible:
		return
	position = cam.unproject_position(ball)
	_radius = position.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
	_left = remaining
	queue_redraw()


func _draw() -> void:
	# The two ends run down towards the bolt as the whole ring tightens.
	var r := maxf(27.0, _radius) + 9.0 + 36.0 * _left
	var sweep := PI * _left
	draw_circle(Vector2.ZERO, _radius, Color(ARC, FlashGuard.alpha(0.13)))
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, Color(INK, 0.72), 5.0, true)
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, Color(ARC, 0.6), 1.5, true)
	for side in [-1, 1]:
		var start := PI * 0.5
		var end: float = start + side * sweep
		draw_arc(Vector2.ZERO, r, start, end, 48, INK, 9.0, true)
		draw_arc(Vector2.ZERO, r, start, end, 48, ARC, 4.0, true)
		var tip := Vector2.from_angle(end) * r
		draw_circle(tip, 6.0, INK)
		draw_circle(tip, 4.0, CORE)
		var points := PackedVector2Array()
		for i in 6:
			var t := i / 5.0
			var offset := 0.0 if i == 0 or i == 5 else (3.0 if i % 2 else -3.0)
			points.append(Vector2(side * lerpf(_radius * 0.82, r, t), offset))
		draw_polyline(points, INK, 5.0, true)
		draw_polyline(points, ARC, 2.0, true)
	draw_set_transform(Vector2(0, r))
	var bolt := PackedVector2Array(BOLT)
	draw_polyline(bolt, INK, 6.0, true)
	draw_colored_polygon(bolt, CORE)
