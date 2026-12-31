extends Control

const Ball := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const StrikeField := preload("res://src/world/events/strike_field.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const ARC := Color("80faff")
const CORE := Color("fff3a6")
const INK := Color("132037")
# After the lens has moved: before it, a ring or a bolt lags one picture behind the ball.
const AFTER_LENS := 120
const TREMBLE_PX := 2.5
# How long a lash is, as a share of the picture's height.
const LASH := 0.16
# Radians a second.
const LASH_TURNS := 7.0
const BROKE_PX := 90.0
const BROKE_RAYS := 9
# The mark on a ball that waits in a thrower: a ring that draws tight round it, and the bolt on a plate below it, where
# it hides neither the ball nor the way ahead. Cream, not the blue of a bolt the ball carries: it throws, and never hurts.
const TIGHT_PX := 12.0
const WIDE_PX := 46.0
const PLATE_PX := 36.0
const PLATE_BOLT := 1.55
const BOLT := [Vector2(3, -20), Vector2(13, -20), Vector2(3, -4), Vector2(12, -4),
	Vector2(-8, 21), Vector2(-3, 3), Vector2(-12, 3), Vector2(3, -20)]

var _camera: ChaseCamera
var _ball: Ball
var _field: StrikeField
var _radius := 0.0
var _left := 0.0
var _bite := 0.0
var _fade := 0.0
var _hot := 0.0
var _lines := PackedVector2Array()
# For each line in _lines whether it is a lash.
var _lashes: Array[bool] = []
# The way the ball's own bolt left it in the last picture.
var _own_way := Vector2.ZERO
# What is left of the sign that a piece broke, from 1 to 0, and where it is.
var _broke := 0.0
var _broke_at := Vector2.INF
var _target := Vector2.INF
var _live := false
var _waits := false
var _warning := -1.0


# Drawn anew in every picture, once the ball and the lens have taken their places for it. No field: nothing is drawn.
func follow(camera: ChaseCamera, ball: Ball, field: StrikeField) -> void:
	_camera = camera
	_ball = ball
	_field = field
	if field == null:
		visible = false


func _process(_delta: float) -> void:
	if _field != null and is_instance_valid(_field):
		track(_camera.cam, _ball.shown_position(), _field)


func track(cam: Camera3D, ball: Vector3, field: StrikeField) -> void:
	var carry := field.carry
	_bite = field.bite_from / carry.FUSE_S
	_fade = field.bite_left / field.ARC_S
	_hot = 1.0 - smoothstep(0.0, 2.0, carry.seconds_left())
	_warning = field.thrower_warning()
	_follow(cam, ball, carry.seconds_left() / carry.FUSE_S)
	if not visible:
		position = Vector2.ZERO
		_left = 0.0
	_lines.clear()
	_lashes.clear()
	_broke = 0.0
	_target = Vector2.INF
	if cam == null:
		return
	var strikes: Vector3 = field.strikes_at(ball)
	if strikes.is_finite() and _warning < 0.0:
		var mark: Vector3 = field.relay.guide(ball) if field.relay != null else strikes
		var at := mark + Vector3.UP * 4.0
		if not cam.is_position_behind(at):
			_target = cam.unproject_position(at) - position
			_live = field.strikes_now()
			_waits = carry.waiting()
	if field.hold_line.is_empty():
		_own_way = Vector2.ZERO
	elif cam.is_position_behind(field.hold_line[-1]):
		_add_line(cam, ball, field.hold_line[-1], true)
	else:
		for i in range(0, field.hold_line.size(), 2):
			_add_line(cam, ball if i == 0 else field.hold_line[i], field.hold_line[i + 1], i == 0)
	_broke = field.broke_left / field.BROKE_S
	_broke_at = _lines[1] if _broke > 0.0 and not _lines.is_empty() else Vector2.INF
	for i in range(0, field.arcs.size(), 2):
		_add_line(cam, field.arcs[i], field.arcs[i + 1], false)
	visible = visible or _target.is_finite() or not _lines.is_empty()
	if visible:
		queue_redraw()


# The ball's own bolt on a Warden starts at the ball's rim. While he is behind the lens it is a short lash that thins out
# his way: a line all the way to the edge looks like a blow that comes in from there and hits the ball.
func _add_line(cam: Camera3D, a: Vector3, b: Vector3, own: bool) -> void:
	var lash := own and cam.is_position_behind(b)
	var ends := PackedVector3Array([a, a]) if lash else _seen_part(cam, a, b)
	if ends.is_empty() or cam.is_position_behind(a) and lash:
		return
	var from := cam.unproject_position(ends[0]) - position
	var to := cam.unproject_position(ends[1]) - position
	if own:
		var rim := cam.unproject_position(a + cam.global_basis.x * Tuning.RADIUS).distance_to(cam.unproject_position(a))
		if lash:
			_own_way = _turned(_way_behind(cam, b))
			to = from + _own_way * (rim + cam.get_viewport().get_visible_rect().size.y * LASH)
		else:
			_own_way = from.direction_to(to)
		from = from.move_toward(to, rim)
	var _more := _lines.append(from)
	_more = _lines.append(to)
	_lashes.append(lash)


# The way to a place behind the lens, as on a map and as his head at the edge points: down, and to his side.
static func _way_behind(cam: Camera3D, at: Vector3) -> Vector2:
	var seen := cam.global_transform.affine_inverse() * at
	var behind := maxf(0.0, (at - cam.global_position).dot(cam.global_basis.z.slide(Vector3.UP).normalized()))
	return Vector2(seen.x, maxf(-seen.y, 0.0) + behind).normalized()


# A lash swings round and never jumps, also from the line it was before he came behind the lens.
func _turned(way: Vector2) -> Vector2:
	if _own_way == Vector2.ZERO:
		return way
	return Vector2.from_angle(rotate_toward(_own_way.angle(), way.angle(), LASH_TURNS * get_process_delta_time()))


# Of a bolt from `a` to `b` the part that is in the picture, or nothing. One that comes from behind the lens or goes out at
# the side is drawn up to the edge, so the player sees where to.
static func _seen_part(cam: Camera3D, a: Vector3, b: Vector3) -> PackedVector3Array:
	for side: Plane in cam.get_frustum():
		var out_a := side.is_point_over(a)
		if out_a and side.is_point_over(b):
			return []
		var cut: Variant = side.intersects_segment(a, b)
		if cut is Vector3:
			if out_a:
				a = cut
			else:
				b = cut
	return [a, b]


func _draw_storm() -> void:
	for i in range(0, _lines.size(), 2):
		var a := _lines[i]
		var b := _lines[i + 1]
		var perp := (b - a).normalized().orthogonal()
		var path := PackedVector2Array([a])
		for j in range(1, 8):
			path.append(a.lerp(b, j / 8.0) + perp * (8 if j % 2 else -5))
		path.append(b)
		if _lashes[i >> 1]:
			_draw_lash(path)
			continue
		draw_polyline(path, INK, 6.0, true)
		draw_polyline(path, Color(ARC, FlashGuard.info(1.0)), 3.0, true)
	if _broke_at.is_finite():
		_draw_broke()
	if _target.is_finite():
		draw_set_transform(_target + _tremble())
		draw_circle(Vector2.ZERO, 24, INK)
		if _live:
			draw_circle(Vector2.ZERO, 23, ARC, false, 3.0, true)
		draw_colored_polygon(PackedVector2Array(BOLT), CORE if _live else ARC)
		draw_set_transform(Vector2.ZERO)


# Thick at the ball and a point at its end.
func _draw_lash(path: PackedVector2Array) -> void:
	for paint: Array in [[INK, 14.0], [Color(ARC, FlashGuard.info(1.0)), 8.0]]:
		var wide: float = paint[1]
		var colour: Color = paint[0]
		for i in path.size() - 1:
			draw_line(path[i], path[i + 1], colour, lerpf(wide, 1.5, float(i) / (path.size() - 2)), true)


# Where the bolt ends as the piece breaks: rays that fly apart, in its own colour, and thin out.
func _draw_broke() -> void:
	var out := 0.6 if MotionPrefs.reduced_motion else 1.0 - _broke
	var near := lerpf(10.0, BROKE_PX * 0.6, out)
	var far := near + BROKE_PX * 0.5 * sin(PI * lerpf(0.35, 1.0, out))
	for i in BROKE_RAYS:
		var way := Vector2.from_angle(TAU * (i + 0.25) / BROKE_RAYS) * (1.0 if i % 2 else 0.7)
		draw_line(_broke_at + way * near, _broke_at + way * far, INK, 9.0 * _broke + 2.0, true)
		draw_line(_broke_at + way * near, _broke_at + way * far, Color(ARC, FlashGuard.info(1.0)), 5.0 * _broke + 1.0, true)


# Half the width the ball has in the picture, and where from its middle the plate with the bolt lies.
func ball_px() -> float:
	return maxf(27.0, _radius)


func plate_at() -> Vector2:
	return Vector2(0.0, ball_px() + PLATE_PX + TIGHT_PX * 2.0)


func _draw_warning() -> void:
	var plate := plate_at()
	var r := ball_px() + TIGHT_PX + (0.0 if MotionPrefs.reduced_motion else WIDE_PX * _warning)
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, INK, 14.0, true)
	draw_arc(Vector2.ZERO, r, 0, TAU, 96, CORE, 7.0, true)
	draw_set_transform(plate)
	draw_circle(Vector2.ZERO, PLATE_PX + 3.0, INK)
	draw_circle(Vector2.ZERO, PLATE_PX, CORE, false, 4.0, true)
	draw_set_transform(plate, 0.0, Vector2.ONE * PLATE_BOLT)
	draw_colored_polygon(PackedVector2Array(BOLT), CORE)
	draw_set_transform(Vector2.ZERO)


# A needle held back by a beat that comes later strains at its mark.
func _tremble() -> Vector2:
	if not _waits or MotionPrefs.reduced_motion:
		return Vector2.ZERO
	var s := SimClock.display_msec() / 1000.0
	return Vector2(sin(s * 61.0), sin(s * 47.0)) * TREMBLE_PX


func _init() -> void:
	process_priority = AFTER_LENS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _follow(cam: Camera3D, ball: Vector3, remaining: float) -> void:
	visible = (remaining > 0.0 or _warning >= 0.0) and cam != null and not cam.is_position_behind(ball)
	if not visible:
		return
	position = cam.unproject_position(ball)
	_radius = position.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
	_left = remaining
	queue_redraw()


func _draw() -> void:
	_draw_storm()
	if _warning >= 0.0:
		_draw_warning()
	if _left <= 0.0:
		return
	# The two ends run down towards the bolt as the whole ring tightens.
	var r := ball_px() + 9.0 + 36.0 * _left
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
