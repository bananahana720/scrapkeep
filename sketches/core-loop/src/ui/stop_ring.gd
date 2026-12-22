extends Control

# The ring round a slow ball, drawn over it: a solid wedge closes in from each
# attacker's side and touches the ball as its hit lands. The break in the ring
# is the way out. Up is ahead of the camera, down is behind it.

const LandingBook := preload("res://src/combat/landing_book.gd")
const Palette := preload("res://src/core/palette.gd")

const BALL_RADIUS_M := 1.05
# Screen sizes at a 1080 line viewport.
const RING_PAD := 46.0
const RING_MIN := 92.0
const WEDGE_LENGTH := 44.0
const WEDGE_REACH := 120.0
const WEDGE_HALF := 17.0
const WEDGE_GROW := 9.0
const INK_WIDTH := 5.0
const RING_INK := 9.0
const RING_LINE := 3.5
# A circle on the ground seen from above reads a little flat.
const SQUASH := 0.82
const LINGER_S := 0.6
const CHEVRON := 15.0
const CHEVRON_RUN := 1.1

var game
# Wedges as last drawn, for checks: attacker id, how far in (0 to 1), and the
# screen direction it comes from.
var wedges: Array = []
var _linger := 0.0
var _run := 0.0


func setup(game_ref) -> void:
	game = game_ref
	name = "StopRing"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func shown() -> bool:
	return _linger > 0.0


func _process(delta: float) -> void:
	var was := shown()
	wedges = []
	if game != null and game.flow.in_play() and LandingBook.slow():
		for hit in LandingBook.incoming():
			if hit.left <= hit.warn:
				wedges.append({"id": hit.id, "near": 1.0 - clampf(hit.left / maxf(hit.warn, 0.001), 0.0, 1.0),
					"dir": _screen_dir(hit.from)})
		_linger = LINGER_S if not wedges.is_empty() else maxf(0.0, _linger - delta)
	else:
		_linger = 0.0
	_run = fmod(_run + delta / CHEVRON_RUN, 1.0)
	if was or shown():
		queue_redraw()


func _screen_dir(point: Vector3) -> Vector2:
	return ground_dir(game.camera.cam, game.player.shown_position(), point)


# Where a world point lies from the ball, as a direction on the screen: up is ahead, down is behind.
static func ground_dir(cam: Camera3D, ball: Vector3, point: Vector3) -> Vector2:
	var forward := -cam.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.05:
		forward = cam.global_basis.y
		forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var to := point - ball
	var out := Vector2(to.dot(right), -to.dot(forward))
	return out.normalized() if out.length() > 0.05 else Vector2.DOWN


func _on_ring(centre: Vector2, dir: Vector2, radius: float) -> Vector2:
	return centre + Vector2(dir.x, dir.y * SQUASH) * radius


func _draw() -> void:
	if not shown() or game == null:
		return
	var cam: Camera3D = game.camera.cam
	var ball: Vector3 = game.player.shown_position()
	if cam.is_position_behind(ball):
		return
	var scale_px := get_viewport_rect().size.y / 1080.0
	var centre := cam.unproject_position(ball)
	var ball_px := centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * BALL_RADIUS_M))
	var radius := maxf(ball_px + RING_PAD * scale_px, RING_MIN * scale_px)
	_draw_ring(centre, radius, scale_px)
	for wedge in wedges:
		var near: float = wedge.near
		var tip_at := lerpf(radius + WEDGE_REACH * scale_px, ball_px * 0.92, near)
		var half := (WEDGE_HALF + WEDGE_GROW * near) * scale_px
		var dir: Vector2 = wedge.dir
		var tip := _on_ring(centre, dir, tip_at)
		var base := _on_ring(centre, dir, tip_at + WEDGE_LENGTH * scale_px)
		var side := (base - tip).orthogonal().normalized() * half
		var shape := PackedVector2Array([tip, base + side, base - side])
		draw_colored_polygon(shape, Palette.HAZARD)
		draw_polyline(PackedVector2Array([tip, base + side, base - side, tip]), Palette.CHARCOAL, INK_WIDTH * scale_px, true)


func _draw_ring(centre: Vector2, radius: float, scale_px: float) -> void:
	var from := 0.0
	var sweep := TAU
	var out := Vector2.ZERO
	if LandingBook.exit_open():
		var yaw := LandingBook.exit_yaw()
		out = _screen_dir(game.player.shown_position() + Vector3(sin(yaw), 0.0, cos(yaw)))
		from = out.angle() + LandingBook.exit_half()
		sweep = TAU - LandingBook.exit_half() * 2.0
	var points := PackedVector2Array()
	for i in 49:
		var angle := from + sweep * float(i) / 48.0
		points.append(_on_ring(centre, Vector2.from_angle(angle), radius))
	draw_polyline(points, Color(Palette.CHARCOAL, 0.85), RING_INK * scale_px, true)
	draw_polyline(points, Palette.SAND, RING_LINE * scale_px, true)
	if out == Vector2.ZERO:
		return
	for i in 2:
		var at := radius + (float(i) + _run) * CHEVRON * 1.5 * scale_px
		var tip := _on_ring(centre, out, at + CHEVRON * scale_px)
		var base := _on_ring(centre, out, at)
		var side := (tip - base).orthogonal().normalized() * CHEVRON * scale_px
		var arrow := PackedVector2Array([base + side, tip, base - side])
		draw_polyline(arrow, Color(Palette.CHARCOAL, 0.9), RING_INK * scale_px, true)
		draw_polyline(arrow, Palette.SAND, RING_LINE * scale_px, true)
