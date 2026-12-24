extends Control

const Tuning := preload("res://src/movement/tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const ARC := Color("80faff")
const CORE := Color("fff3a6")
const INK := Color("132037")
const TREMBLE_PX := 2.5
const SIGN := preload("res://src/world/events/carried_strike.gd").SIGN
const SIGN_PX := 24.0
const BOLT := [Vector2(3, -20), Vector2(13, -20), Vector2(3, -4), Vector2(12, -4),
	Vector2(-8, 21), Vector2(-3, 3), Vector2(-12, 3), Vector2(3, -20)]

var _radius := 0.0
var _left := 0.0
var _bite := 0.0
var _fade := 0.0
var _hot := 0.0
var _lines := PackedVector2Array()
var _target := Vector2.INF
var _live := false
var _waits := false


# `by_edge`: the sign of the place stands at the edge of the picture.
func track(cam: Camera3D, ball: Vector3, field, by_edge := false) -> void:
	var carry = field.carry
	_bite = field.bite_from / carry.FUSE_S
	_fade = field.bite_left / field.ARC_S
	_hot = 1.0 - smoothstep(0.0, 2.0, carry.seconds_left())
	_follow(cam, ball, carry.seconds_left() / carry.FUSE_S)
	if not visible:
		position = Vector2.ZERO
		_left = 0.0
	_lines.clear()
	_target = Vector2.INF
	if cam == null:
		return
	# A fight's place has the sign both while the bolt lies there and while the ball brings one.
	var mark: Vector3 = field.relay.guide(ball) if field.relay != null else carry.needle()
	if mark.is_finite() and not by_edge:
		var at := mark + Vector3.UP * 4.0
		if not cam.is_position_behind(at):
			_target = cam.unproject_position(at) - position
			_live = carry.live() or carry.seconds_left() > 0.0
			_waits = carry.waiting()
	for i in range(0, field.arcs.size(), 2):
		var a: Vector3 = field.arcs[i]
		var b: Vector3 = field.arcs[i + 1]
		if not cam.is_position_behind(a) and not cam.is_position_behind(b):
			_lines.append(cam.unproject_position(a) - position)
			_lines.append(cam.unproject_position(b) - position)
	visible = visible or _target.is_finite() or not _lines.is_empty()
	if visible:
		queue_redraw()


func _draw_storm() -> void:
	for i in range(0, _lines.size(), 2):
		var a := _lines[i]
		var b := _lines[i + 1]
		var perp := (b - a).normalized().orthogonal()
		var path := PackedVector2Array([a])
		for j in range(1, 8):
			path.append(a.lerp(b, j / 8.0) + perp * (8 if j % 2 else -5))
		path.append(b)
		draw_polyline(path, INK, 6.0, true)
		draw_polyline(path, Color(ARC, FlashGuard.info(1.0)), 3.0, true)
	if _target.is_finite():
		draw_sign(self, _target + _tremble(), SIGN_PX, _live)


# The sign of the bolt's place in the picture, or nothing.
func shown_sign() -> String:
	return SIGN if visible and _target.is_finite() else ""


static func draw_sign(canvas: CanvasItem, at: Vector2, radius: float, live: bool) -> void:
	var share := radius / SIGN_PX
	canvas.draw_circle(at, radius, INK, true, -1.0, true)
	if live:
		canvas.draw_circle(at, radius - share, ARC, false, 3.0 * share, true)
	canvas.draw_colored_polygon(PackedVector2Array(BOLT.map(func(point: Vector2): return at + point * share)), CORE if live else ARC)


# A needle held back by a beat that comes later strains at its mark.
func _tremble() -> Vector2:
	if not _waits or MotionPrefs.reduced_motion:
		return Vector2.ZERO
	var s := SimClock.display_msec() / 1000.0
	return Vector2(sin(s * 61.0), sin(s * 47.0)) * TREMBLE_PX


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _follow(cam: Camera3D, ball: Vector3, remaining: float) -> void:
	visible = remaining > 0.0 and cam != null and not cam.is_position_behind(ball)
	if not visible:
		return
	position = cam.unproject_position(ball)
	_radius = position.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
	_left = remaining
	queue_redraw()


func _draw() -> void:
	_draw_storm()
	if _left <= 0.0:
		return
	# The two ends run down towards the bolt as the whole ring tightens.
	var r := maxf(27.0, _radius) + 9.0 + 36.0 * _left
	var sweep := PI * _left
	draw_circle(Vector2.ZERO, _radius, Color(ARC, FlashGuard.alpha(0.13)))
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, INK, 6.0, true)
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, Color(ARC, 0.6), 1.5, true)
	for side in [-1, 1]:
		var start := PI * 0.5
		var end: float = start + side * sweep
		if _fade > 0.0 and _bite > _left:
			var cut: float = start + side * PI * _bite
			var torn := r + 18.0 * (1.0 - _fade)
			draw_arc(Vector2.ZERO, torn, end, cut, 24, Color(INK, _fade), 12.0, true)
			draw_arc(Vector2.ZERO, torn, end, cut, 24, Color(CORE, FlashGuard.info(_fade)), 6.0, true)
		draw_arc(Vector2.ZERO, r, start, end, 48, INK, 10.0 + _hot * 5.0, true)
		draw_arc(Vector2.ZERO, r, start, end, 48, ARC, 4.0 + _hot * 5.0, true)
		var tip := Vector2.from_angle(end) * r
		var tail: float = end + side * 0.28
		draw_arc(Vector2.ZERO, r, end, tail, 12, INK, 10.0, true)
		draw_arc(Vector2.ZERO, r, end, tail, 12, CORE, 5.0, true)
		draw_circle(tip, 10.5, INK)
		draw_circle(tip, 8.0, CORE)
		var points := PackedVector2Array()
		for i in 6:
			var t := i / 5.0
			var offset := 0.0 if i == 0 or i == 5 else (3.0 if i % 2 else -3.0)
			points.append(Vector2(side * lerpf(_radius * 0.82, r + 22.0 * _hot, t), offset))
		draw_polyline(points, INK, 5.0, true)
		draw_polyline(points, ARC, 2.0, true)
	draw_set_transform(Vector2(0, r))
	var bolt := PackedVector2Array(BOLT)
	draw_polyline(bolt, INK, 7.0, true)
	draw_colored_polygon(bolt, CORE)
