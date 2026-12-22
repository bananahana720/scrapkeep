extends Control

# On the held picture of a lost run: a hand-drawn loop round the thing that did it, or an arrow in the same
# stroke at the edge when it is out of the picture. The camera stays where the player left it.

const Palette := preload("res://src/core/palette.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")

const DRAW_S := 0.28
const SHADE := Color(0.02, 0.03, 0.04, 0.42)
const STROKE := 7.0
const UNDER := Color(0.02, 0.03, 0.04, 0.7)
const ROOM := 1.15
const LOOP_MIN := 44.0
const LOOP_MAX_SHARE := 0.42
const LOOP_STEPS := 56
# Flags and beams may stick out of the loop, so a figure counts as at most this many times its own radius.
const TALLEST := 4.0
const FLAT := 0.08
# What nobody stands behind and what comes up this close is where the ball is.
const UNDER_BALL := 3.0
const BALL_REACH := 1.7
# A body this far over the edge, in shares of its loop, still counts as in the picture.
const LOOP_OVER := 0.4
# The pencil overshoots where it began, as a hand does.
const LOOP_TURN := TAU * 1.08
const EDGE := 96.0
const ARROW := 74.0

var _game
var _body: Node3D
var _from := Vector3.INF
# The middle of the whole figure, and how far it goes from there.
var _middle := Vector3.INF
var _reach := 1.0
var _t := 0.0


func setup(game) -> void:
	_game = game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# `row` is the day as it was kept, `blow` the last blow that landed, if it was the one that ended the run.
func show_hit(row: Dictionary, blow: Dictionary) -> void:
	_t = 0.0
	var source := String(row.get("by", ""))
	_from = Vector3(blow["from"]) if source != "" and String(blow.get("source", "")) == source and blow.get("from") is Vector3 else Vector3.INF
	_body = _culprit(source)
	_measure()
	queue_redraw()


func clear() -> void:
	_body = null
	_from = Vector3.INF
	_middle = Vector3.INF
	queue_redraw()


func step(delta: float) -> void:
	_t = minf(_t + delta, DRAW_S)
	queue_redraw()


# Where the thing is, or INF when nobody can point at it.
func place() -> Vector3:
	return _body.global_position if is_instance_valid(_body) and _body.is_inside_tree() else _from


# {centre, radius} on screen while the thing is in the picture, else an empty one.
func loop_on(cam: Camera3D, frame: Vector2) -> Dictionary:
	var at := _middle
	if not at.is_finite() or cam.is_position_behind(at):
		return {}
	var centre := cam.unproject_position(at)
	var px := (cam.unproject_position(at + cam.global_basis.x * _reach) - centre).length()
	var radius := clampf(px * ROOM, LOOP_MIN, frame.y * LOOP_MAX_SHARE)
	if not Rect2(Vector2.ZERO, frame).grow(radius * LOOP_OVER).has_point(centre):
		return {}
	return {"centre": centre, "radius": radius}


func arrow_way(cam: Camera3D) -> Vector2:
	return StopRing.ground_dir(cam, _game.ctx.player.shown_position(), place())


func _measure() -> void:
	_middle = place()
	_reach = 1.0
	if not is_instance_valid(_body):
		var ball: Vector3 = _game.ctx.player.shown_position()
		if _from.is_finite() and Vector2(_from.x - ball.x, _from.z - ball.z).length() < UNDER_BALL:
			_middle = ball
			_reach = BALL_REACH
		return
	var own = _body.get("radius")
	_reach = maxf(0.5, float(own)) if own is float else 1.0
	var figure: Node = _body.visual_root() if _body.has_method("visual_root") else _body
	var box := AABB()
	for view: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		var part := view.global_transform * view.get_aabb()
		# Marks painted on the ground and long beams are not the figure.
		if part.size.y < FLAT or part.get_longest_axis_size() > _reach * TALLEST * 2.0:
			continue
		box = part if box.size == Vector3.ZERO else box.merge(part)
	if box.size != Vector3.ZERO:
		_middle = box.get_center()
		_reach = clampf(box.get_longest_axis_size() * 0.5, _reach, _reach * TALLEST)


# Several of a kind may stand about: the one that hit is the nearest to where the blow came from.
func _culprit(source: String) -> Node3D:
	if source.begins_with("warden") and is_instance_valid(_game.flow.warden):
		return _game.flow.warden
	var origin: Vector3 = _from if _from.is_finite() else _game.ctx.player.shown_position()
	var best: Node3D = null
	for body in get_tree().get_nodes_in_group("enemy"):
		if not (body is Node3D) or String(body.get("kind")) != source:
			continue
		if best == null or body.global_position.distance_squared_to(origin) < best.global_position.distance_squared_to(origin):
			best = body
	return best


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(SHADE, SHADE.a * _t / DRAW_S))
	var cam := get_viewport().get_camera_3d()
	if cam == null or not place().is_finite():
		return
	var seen := loop_on(cam, size)
	if not seen.is_empty():
		_stroke(_loop(seen["centre"], seen["radius"]))
		return
	var way := arrow_way(cam)
	var half := size * 0.5 - Vector2.ONE * EDGE
	var tip := size * 0.5 + way * minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
	_stroke(PackedVector2Array([tip - way * ARROW * 1.7, tip]))
	_stroke(PackedVector2Array([tip - way.rotated(0.62) * ARROW, tip, tip - way.rotated(-0.62) * ARROW]))


func _loop(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var shown := int(ceilf(LOOP_STEPS * _t / DRAW_S))
	for i in shown + 1:
		var turn := LOOP_TURN * i / LOOP_STEPS
		var wobble := 1.0 + 0.035 * sin(turn * 2.0 + 0.7) + 0.05 * turn / LOOP_TURN
		points.append(centre + Vector2.from_angle(turn - 2.2) * radius * wobble * Vector2(1.06, 0.97))
	return points


func _stroke(points: PackedVector2Array) -> void:
	if points.size() < 2:
		return
	draw_polyline(points, UNDER, STROKE + 5.0, true)
	draw_polyline(points, Palette.HAZARD, STROKE, true)
	for end in [points[0], points[-1]]:
		draw_circle(end, STROKE * 0.5, Palette.HAZARD, true, -1.0, true)
