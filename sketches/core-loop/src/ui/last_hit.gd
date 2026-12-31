extends Control

# On the held picture of a lost run: what did it keeps its colours, everything else steps back, and a loop is
# drawn by hand round the whole of it. A thing out of the picture gets an arrow in the same stroke at the edge.
# Beside the loop or the arrow stands the picture of the thing, clear of both and of the ball.
# The camera stays where the player left it.
# Was a way out of the mark open (combat/open_way.gd), an arrow in teal shows it on the ground once the loop is closed.

const Palette := preload("res://src/core/palette.gd")
const StopRing := preload("res://src/ui/stop_ring.gd")
const CutOut := preload("res://src/ui/cut_out.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const OpenWay := preload("res://src/combat/open_way.gd")
const LOOK := preload("res://assets/shaders/last_hit.gdshader")

enum { NOBODY, BODY, FLOOR, SELF, AWAY }

# The sparks of the blow burn out while the rest steps back. Then the loop closes.
const BACK_S := 0.3
const LOOP_AT_S := 0.42
const DRAW_S := 0.28
const WAY_AT_S := 0.9
const WAY_HEAD_M := 1.3
const STROKE := 7.0
const UNDER := Color(0.02, 0.03, 0.04, 0.7)
const ROOM := 1.08
const LOOP_MIN := 44.0
const LOOP_MAX_SHARE := 0.47
const LOOP_STEPS := 56
# Flags and beams may stick out of the loop, so a part counts up to this many times the figure's own radius.
const TALLEST := 4.0
const FLAT := 0.08
# What nobody stands behind and what comes up this close is the ground under the ball.
const UNDER_BALL := 3.0
const FLOOR_REACH := 2.6
const BALL_REACH := 1.7
# These are no thing in the world: the ball's own heat, and what sits on it.
const ITS_OWN := ["heat_cook_off", "cut_governor"]
# A thing this far over the edge, in shares of its loop, still counts as in the picture.
const LOOP_OVER := 0.4
# The pencil overshoots where it began, as a hand does.
const LOOP_TURN := TAU * 1.08
const EDGE := 96.0
const ARROW := 74.0
# For a screen 900 high.
const FOE_PX := 200.0
const FOE_GAP := 14.0
const FOE_EDGE := 24.0
# Where the picture may stand: this many places on each of so many rings round the mark, each so much wider.
const FOE_PLACES := 48
const FOE_RINGS := 5
const FOE_STEP := 30.0

var kind := NOBODY
# The picture of what did it, as the day was kept.
var foe := ""
var cut: CutOut
var _game
var _body: Node3D
var _from := Vector3.INF
# Points round all of its parts.
var _hull := PackedVector3Array()
var _spot := Vector3.INF
var _reach := 0.0
# From the ball to where it was safe, and the frame of the blow it belongs to.
var way_out := PackedVector3Array()
var _way_frame := -1
var _t := 0.0
var _known := false
var _rest: ColorRect
var _look := ShaderMaterial.new()


func setup(game) -> void:
	_game = game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_look.shader = LOOK
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rest = ColorRect.new()
	_rest.material = _look
	_rest.show_behind_parent = true
	_rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rest)
	_rest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game.events.player_blow.connect(_see_way_out)


# The marks are gone a moment later, so the last blow is looked at while it lands.
func _see_way_out(blow: Dictionary) -> void:
	if not is_inside_tree() or not _game.run.took_last_health():
		return
	var ball: Vector3 = _game.ctx.player.ball_position()
	way_out = OpenWay.find(OpenWay.marks(get_tree()), _game.ctx.terrain, ball, _game.ctx.player.state.velocity, Callable(_game.combat, "_ball_can_roll"))
	_way_frame = blow["frame"]


# `row` is the day as it was kept, `blow` the last blow that landed, if it was the one that ended the run.
func show_hit(row: Dictionary, blow: Dictionary) -> void:
	var seen_way := way_out
	clear()
	var source := String(row.get("by", ""))
	_from = Vector3(blow["from"]) if source != "" and String(blow.get("source", "")) == source and blow.get("from") is Vector3 else Vector3.INF
	foe = String(row.get("foe", "")) if source != "" else ""
	_body = _culprit(source, blow.get("by") if _from.is_finite() else null)
	_known = source != ""
	if int(blow.get("frame", -2)) == _way_frame and source == String(blow.get("source", "")):
		way_out = seen_way
	_measure(source)
	_play_out(true)
	_look_again()
	queue_redraw()


func clear() -> void:
	_play_out(false)
	kind = NOBODY
	foe = ""
	_known = false
	_t = 0.0
	_body = null
	_from = Vector3.INF
	_spot = Vector3.INF
	_reach = 0.0
	way_out = PackedVector3Array()
	_hull.clear()
	if cut != null:
		cut.let_go()
		cut.queue_free()
		cut = null
	_look.set_shader_parameter("cut", null)
	_look.set_shader_parameter("cut_steps_back", false)
	_look.set_shader_parameter("reach", 0.0)
	_look.set_shader_parameter("on", 0.0)
	queue_redraw()


func step(delta: float) -> void:
	var was := _t
	_t += delta
	_look.set_shader_parameter("on", clampf(_t / BACK_S, 0.0, 1.0))
	# The figure may still have carried a flash of the blow in the first look.
	# The plates of the ball still fly.
	if kind in [SELF, FLOOR] or (was < LOOP_AT_S and _t >= LOOP_AT_S):
		_look_again()
	queue_redraw()


# Where the thing is, or INF when nobody can point at it.
func place() -> Vector3:
	if kind == SELF:
		return _game.ctx.player.shown_position()
	return _body.global_position if is_instance_valid(_body) and _body.is_inside_tree() else (_spot if _spot.is_finite() else _from)


# {centre, half} of the loop on screen while the thing is in the picture, else an empty one. Every part of the
# thing is inside.
func loop_on(cam: Camera3D, frame: Vector2) -> Dictionary:
	if _hull.is_empty() or cam.is_position_behind(_middle()):
		return {}
	var seen := PackedVector2Array()
	for at in _hull:
		if not cam.is_position_behind(at):
			seen.append(cam.unproject_position(at))
	var box := Rect2(seen[0], Vector2.ZERO)
	for at in seen:
		box = box.expand(at)
	var centre := box.get_center()
	var half := (box.size * 0.5).max(Vector2.ONE)
	var far := 1.0
	for at in seen:
		far = maxf(far, ((at - centre) / half).length())
	half = (half * far * ROOM).clamp(Vector2.ONE * LOOP_MIN, Vector2(frame.x, frame.y) * LOOP_MAX_SHARE)
	if not Rect2(Vector2.ZERO, frame).grow(minf(half.x, half.y) * LOOP_OVER).has_point(centre):
		return {}
	return {"centre": centre, "half": half}


func arrow_way(cam: Camera3D) -> Vector2:
	return StopRing.ground_dir(cam, _game.ctx.player.shown_position(), place())


func _middle() -> Vector3:
	var box := AABB(_hull[0], Vector3.ZERO)
	for at in _hull:
		box = box.expand(at)
	return box.get_center()


func _measure(source: String) -> void:
	var ball: Vector3 = _game.ctx.player.shown_position()
	if is_instance_valid(_body):
		kind = BODY
		# Its own body, not a place in a crowd's batch, and without the white of the last blow.
		if _body.has_method("stand_clear"):
			_body.stand_clear()
		var own = _body.get("radius")
		for root: Node in _body.figure() if _body.has_method("figure") else [_body]:
			_cut_out(root, maxf(0.5, float(own)) if own is float else 1.0)
	elif source in ITS_OWN:
		kind = SELF
		for root in _ball():
			_cut_out(root, 1.0)
		# Its plates still fly, so the loop goes round where it broke.
		_hull.clear()
		for side in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_hull.append_array([ball + side * BALL_REACH, ball - side * BALL_REACH])
	elif _from.is_finite():
		var mark: Dictionary = _game.combat.ground_mark(source)
		if mark.is_empty() and Vector2(_from.x - ball.x, _from.z - ball.z).length() < UNDER_BALL:
			mark = {"at": Vector3(ball.x, _game.ctx.terrain.ground_below(ball), ball.z), "reach": FLOOR_REACH}
		kind = AWAY if mark.is_empty() else FLOOR
		if kind == FLOOR:
			_spot = mark["at"]
			_reach = mark["reach"]
			# Here the ball is what lies in front: it steps back, the ground does not.
			for root in _ball():
				_cut_out(root, 1.0)
			_hull.clear()
			for i in LOOP_STEPS:
				_hull.append(_spot + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / LOOP_STEPS) * _reach)
	if _hull.is_empty() and place().is_finite() and kind != AWAY:
		_hull.append(place())


func _cut_out(figure: Node, radius: float) -> void:
	var parts := []
	for view: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		var box := view.get_aabb()
		var part := view.global_transform * box
		# Marks painted on the ground and long beams are not the figure.
		if part.size.y < FLAT or part.get_longest_axis_size() > radius * TALLEST * 2.0:
			continue
		parts.append(view)
		for i in 8:
			_hull.append(view.global_transform * box.get_endpoint(i))
	if parts.is_empty():
		return
	if cut == null:
		cut = CutOut.new()
		add_child(cut)
		_look.set_shader_parameter("cut", cut.get_texture())
	cut.take(cut.views() + parts)


# What is left of the ball: the cage with the pilot, and the plates.
func _ball() -> Array:
	var fall = _game.presentation.get("ball_break") if _game.presentation != null else null
	return [_game.ctx.player.visual_root(), fall].filter(func(root): return root != null)


func _look_again() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	if cut != null:
		cut.draw_through(cam, Vector2i(get_viewport().get_visible_rect().size))
	_look.set_shader_parameter("cut_steps_back", kind == FLOOR)
	if kind == FLOOR:
		var up := tan(deg_to_rad(cam.fov) * 0.5)
		var frame := get_viewport().get_visible_rect().size
		_look.set_shader_parameter("opening", Vector2(up * frame.x / frame.y, up))
		_look.set_shader_parameter("lens", cam.get_camera_transform().basis.orthonormalized())
		_look.set_shader_parameter("spot", _spot - cam.get_camera_transform().origin)
		_look.set_shader_parameter("reach", _reach)


# The world stands still, but the sparks and splinters of the blow burn out.
func _play_out(on: bool) -> void:
	if _game.presentation != null and _game.presentation.has_method("play_out"):
		_game.presentation.play_out(on)


# Several of a kind may stand about: the one that hit is the nearest to where the blow came from.
func _culprit(source: String, by) -> Node3D:
	if is_instance_valid(by) and by is Node3D and by.is_inside_tree() and by.has_method("figure"):
		return by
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
	var cam := get_viewport().get_camera_3d()
	if cam == null or _t < LOOP_AT_S or not _known:
		return
	var drawn := minf(1.0, (_t - LOOP_AT_S) / DRAW_S)
	var px := foe_px(size)
	FoeShapes.draw_on(self, foe, foe_at(cam, size), px, drawn)
	_draw_way_out(cam)
	if not place().is_finite():
		return
	var seen := loop_on(cam, size)
	if not seen.is_empty():
		_stroke(_ground_loop(cam, drawn) if kind == FLOOR else _loop(seen["centre"], seen["half"], drawn))
		return
	var way := arrow_way(cam)
	var tip := _tip(way, size)
	_stroke(PackedVector2Array([tip - way * ARROW * 1.7, tip]))
	_stroke(PackedVector2Array([tip - way.rotated(0.62) * ARROW, tip, tip - way.rotated(-0.62) * ARROW]))


func _draw_way_out(cam: Camera3D) -> void:
	if way_out.size() < 2 or _t < WAY_AT_S:
		return
	var drawn := minf(1.0, (_t - WAY_AT_S) / DRAW_S)
	var tip := way_out[-1]
	var way := (tip - way_out[0]).slide(Vector3.UP).normalized()
	var points := PackedVector2Array()
	for at in way_out.slice(0, maxi(2, ceili(way_out.size() * drawn))):
		if cam.is_position_behind(at):
			return
		points.append(cam.unproject_position(at))
	_stroke(points, EventKinds.role_color("live"))
	if drawn < 1.0:
		return
	var head := PackedVector2Array()
	for at: Vector3 in [tip - way.rotated(Vector3.UP, 0.62) * WAY_HEAD_M, tip, tip - way.rotated(Vector3.UP, -0.62) * WAY_HEAD_M]:
		if cam.is_position_behind(at):
			return
		head.append(cam.unproject_position(at))
	_stroke(head, EventKinds.role_color("live"))


static func _tip(way: Vector2, frame: Vector2) -> Vector2:
	var half := frame * 0.5 - Vector2.ONE * EDGE
	return frame * 0.5 + way * minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))


static func foe_px(frame: Vector2) -> float:
	return maxf(FoeShapes.SMALL_BELOW, FOE_PX * minf(frame.x / 1600.0, frame.y / 900.0))


# The part of the screen that the drawn loop or arrow takes, or the ball when nothing is pointed at.
func mark_on(cam: Camera3D, frame: Vector2) -> Rect2:
	if not place().is_finite():
		return ball_on(cam)
	var seen := loop_on(cam, frame)
	var points := PackedVector2Array()
	if seen.is_empty():
		var way := arrow_way(cam)
		var tip := _tip(way, frame)
		points = [tip, tip - way * ARROW * 1.7, tip - way.rotated(0.62) * ARROW, tip - way.rotated(-0.62) * ARROW]
	else:
		points = _ground_loop(cam, 1.0) if kind == FLOOR else _loop(seen["centre"], seen["half"], 1.0)
	var out := Rect2(points[0], Vector2.ZERO)
	for at in points:
		out = out.expand(at)
	return out.grow(STROKE).intersection(Rect2(Vector2.ZERO, frame))


func ball_on(cam: Camera3D) -> Rect2:
	var ball: Vector3 = _game.ctx.player.shown_position()
	var middle := cam.unproject_position(ball)
	var far := middle.distance_to(cam.unproject_position(ball + cam.global_basis.x * BALL_REACH))
	return Rect2(middle, Vector2.ZERO).grow(far)


# The part of the screen that the arrow out of the mark takes. Far off the screen when there is none.
func way_on(cam: Camera3D) -> Rect2:
	var out := Rect2(-Vector2.ONE * 1e6, Vector2.ZERO)
	for at in way_out:
		if not cam.is_position_behind(at):
			out = Rect2(cam.unproject_position(at), Vector2.ZERO) if out.position.x < -1e5 else out.expand(cam.unproject_position(at))
	return out.grow(STROKE)


# The middle of the picture: as near as it can stand to the mark's side away from the ball, clear of both and of the arrow. In the
# far corner when the mark fills the screen.
func foe_at(cam: Camera3D, frame: Vector2) -> Vector2:
	var half := foe_px(frame) * 0.5
	var room := Rect2(Vector2.ZERO, frame).grow(-FOE_EDGE - half)
	var mark := mark_on(cam, frame)
	var ball := ball_on(cam)
	var arrow := way_on(cam)
	var near := mark.grow(FOE_GAP + half)
	var wish := Vector2(near.position.x if near.get_center().x < ball.get_center().x else near.end.x, near.get_center().y)
	var best := Vector2.INF
	for ring in FOE_RINGS:
		var round_it := near.grow(ring * FOE_STEP)
		for i in FOE_PLACES:
			var way := Vector2.from_angle(TAU * i / FOE_PLACES)
			way *= round_it.size * 0.5 / maxf(absf(way.x), absf(way.y))
			var at := (round_it.get_center() + way).clamp(room.position, room.end)
			var piece := Rect2(at, Vector2.ZERO).grow(half)
			if at.distance_squared_to(wish) < best.distance_squared_to(wish) and not piece.intersects(mark) and not piece.intersects(ball) and not piece.intersects(arrow):
				best = at
	if best.is_finite():
		return best
	var middle := ball.get_center()
	return Vector2(room.position.x if middle.x > frame.x * 0.5 else room.end.x, room.position.y if middle.y > frame.y * 0.5 else room.end.y)


static func _hand(turn: float) -> float:
	return 1.0 + 0.02 * sin(turn * 2.0 + 0.7) + 0.05 * turn / LOOP_TURN


func _loop(centre: Vector2, half: Vector2, drawn: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in int(ceilf(LOOP_STEPS * drawn)) + 1:
		var turn := LOOP_TURN * i / LOOP_STEPS
		points.append(centre + Vector2.from_angle(turn - 2.2) * half * _hand(turn))
	return points


# Lies on the ground, so it cannot be read as a loop round the ball.
func _ground_loop(cam: Camera3D, drawn: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in int(ceilf(LOOP_STEPS * drawn)) + 1:
		var turn := LOOP_TURN * i / LOOP_STEPS
		var at := _spot + Vector3.RIGHT.rotated(Vector3.UP, turn) * _reach * ROOM * _hand(turn)
		if not cam.is_position_behind(at):
			points.append(cam.unproject_position(at))
	return points


func _stroke(points: PackedVector2Array, ink := Palette.HAZARD) -> void:
	if points.size() < 2:
		return
	draw_polyline(points, UNDER, STROKE + 5.0, true)
	draw_polyline(points, ink, STROKE, true)
	for end in [points[0], points[-1]]:
		draw_circle(end, STROKE * 0.5, ink, true, -1.0, true)
