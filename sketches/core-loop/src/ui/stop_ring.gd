extends Control

# Red light round a slow ball, drawn over it: a solid wedge closes in from each attacker's side
# and touches the ball as its hit lands. Two cream arrowheads show the side nobody covers.
# Up is ahead of the camera, down is behind it.

const LandingBook := preload("res://src/combat/landing_book.gd")
const Palette := preload("res://src/core/palette.gd")
const DangerMark := preload("res://src/ui/danger_mark.gd")

const BALL_RADIUS_M := 1.05
# Screen sizes at a 1080 line viewport.
const RING_PAD := 46.0
const RING_MIN := 92.0
const WEDGE_LENGTH := 44.0
const WEDGE_REACH := 120.0
const WEDGE_HALF := 17.0
const WEDGE_GROW := 9.0
# A circle on the ground seen from above reads a little flat.
const SQUASH := 0.82
const LINGER_S := 0.6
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


# {centre, ball, radius, scale}: where the ring lies on the screen, empty while it is not to be seen.
func _place() -> Dictionary:
	var cam: Camera3D = game.camera.cam if shown() and game != null else null
	if cam == null or cam.is_position_behind(game.player.shown_position()):
		return {}
	var ball: Vector3 = game.player.shown_position()
	var scale_px := get_viewport_rect().size.y / 1080.0
	var centre := cam.unproject_position(ball)
	var ball_px := centre.distance_to(cam.unproject_position(ball + cam.global_basis.x * BALL_RADIUS_M))
	return {"centre": centre, "ball": ball_px, "radius": maxf(ball_px + RING_PAD * scale_px, RING_MIN * scale_px), "scale": scale_px}


# Whether a wedge comes nearer than `reach` to a place on the screen, on its whole way in to the ball.
func touches(place: Vector2, reach: float) -> bool:
	var at := _place()
	return not at.is_empty() and wedges.any(func(wedge: Dictionary) -> bool:
		var out := _on_ring(at.centre, wedge.dir, at.radius + (WEDGE_REACH + WEDGE_LENGTH) * at.scale)
		return Geometry2D.get_closest_point_to_segment(place, at.centre, out).distance_to(place) < reach + (WEDGE_HALF + WEDGE_GROW) * at.scale)


func _draw() -> void:
	var at := _place()
	if at.is_empty():
		return
	var scale_px: float = at.scale
	var centre: Vector2 = at.centre
	var ball_px: float = at.ball
	var radius: float = at.radius
	_draw_way_out(centre, radius, scale_px)
	for wedge in wedges:
		var near: float = wedge.near
		var tip_at := lerpf(radius + WEDGE_REACH * scale_px, ball_px * 0.92, near)
		var half := (WEDGE_HALF + WEDGE_GROW * near) * scale_px
		var dir: Vector2 = wedge.dir
		var tip := _on_ring(centre, dir, tip_at)
		var base := _on_ring(centre, dir, tip_at + WEDGE_LENGTH * scale_px)
		var side := (base - tip).orthogonal().normalized() * half
		var glow := (tip - base) * 0.5 * near
		draw_colored_polygon(PackedVector2Array([tip, base + side * 1.5 - glow, base - side * 1.5 - glow]), Color(Palette.HAZARD, 0.25))
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color(Palette.HAZARD, lerpf(0.55, 1.0, near)))


func _draw_way_out(centre: Vector2, radius: float, scale_px: float) -> void:
	if not LandingBook.exit_open():
		return
	var yaw := LandingBook.exit_yaw()
	var out := _screen_dir(game.player.shown_position() + Vector3(sin(yaw), 0.0, cos(yaw)))
	for i in 2:
		var at := radius + (float(i) + _run) * DangerMark.ARROW * 1.5 * scale_px
		var base := _on_ring(centre, out, at)
		var dir := (_on_ring(centre, out, at + 1.0) - base).normalized()
		DangerMark.draw_arrowhead(self, DangerMark.arrowhead(base, dir, DangerMark.ARROW * scale_px), scale_px)
