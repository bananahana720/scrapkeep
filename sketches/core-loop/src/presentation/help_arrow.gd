extends Node3D

# The V that turns over the thing a boss's help points at. It stands only where it hides nothing: ahead of
# the ball in the picture, off the ball and off every danger mark, also those it would lie across from the
# eye. While it does not stand, `lost_at` says where the edge of the picture has to point instead.

const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# After every camera correction of the frame and before the marks at the edge (ui/edge_markers.gd) read it.
const AFTER_LENS := 110
# How high it hangs, and the room it turns and bobs in there.
const OVER_M := 3.4
const REACH_M := 2.3
const TALL_M := 1.7
const ROUND := 8
# Every limit has two values: x while it stands, y before it comes back.
const BALL_AIR := Vector2(6.0, 36.0)
# Round a ball that stands in a danger mark the red wedge comes in from this far (ui/danger_mark.gd).
const WEDGE_AIR := 145.0
const EDGE_AIR := Vector2(4.0, 48.0)
const AHEAD_M := Vector2(0.0, 3.0)
const MARK_AIR_M := Vector2(0.6, 2.4)
# The ball is on the thing itself: nothing is left to point at.
const HERE_M := Vector2(6.0, 4.0)
# Over a mark, at the height of a ball's middle.
const MARK_UP := 1.0

var ball := Callable()
var _wanted := false
var _goal := Vector3.ZERO
var _here := false


func _init() -> void:
	name = "HelpArrow"
	process_priority = AFTER_LENS
	hide()


# Asks for it over `goal`, a place on the floor, or takes it away.
func want(on: bool, goal: Vector3) -> void:
	_wanted = on
	_goal = goal
	if not on:
		hide()
		_here = false


# The place it can not stand over now, INF while it stands or is not asked for.
func lost_at() -> Vector3:
	return _goal if _wanted and not visible and not _here else Vector3.INF


func _process(_delta: float) -> void:
	if not _wanted:
		return
	var at: Vector3 = ball.call() if ball.is_valid() else Vector3.INF
	_here = (_goal - at).slide(Vector3.UP).length() < (HERE_M.x if _here else HERE_M.y)
	visible = fits(get_viewport().get_camera_3d(), at, get_tree().get_nodes_in_group(Threat.GROUP))


func fits(cam: Camera3D, at: Vector3, dangers: Array) -> bool:
	if cam == null:
		return false
	var was := visible
	var size := cam.get_viewport().get_visible_rect().size
	var box := Rect2()
	for point in _room(REACH_M):
		if cam.is_position_behind(point):
			return false
		var spot := cam.unproject_position(point)
		box = box.expand(spot) if box.has_area() else Rect2(spot, Vector2.ONE)
	if not Rect2(Vector2.ZERO, size).grow(-_limit(EDGE_AIR, was)).encloses(box):
		return false
	var red := dangers.filter(func(node): return is_instance_valid(node) and node.has_method("contains"))
	if at.is_finite():
		var ahead := -cam.global_basis.z.slide(Vector3.UP).normalized()
		if (_goal - at).dot(ahead) < _limit(AHEAD_M, was):
			return false
		var air := _limit(BALL_AIR, was)
		if red.any(func(node): return node.contains(at)):
			air += WEDGE_AIR
		if not cam.is_position_behind(at):
			var middle := cam.unproject_position(at)
			var round_ball := middle.distance_to(cam.unproject_position(at + cam.global_basis.x * Tuning.RADIUS))
			if middle.distance_to(middle.clamp(box.position, box.end)) < round_ball + air:
				return false
	var under := _behind(cam, _room(REACH_M + _limit(MARK_AIR_M, was)))
	under.append(_goal + Vector3.UP * MARK_UP)
	return not red.any(func(node): return under.any(func(point): return node.contains(point)))


static func _limit(pair: Vector2, stands: bool) -> float:
	return pair.x if stands else pair.y


# Points all over the room it turns in, `reach` wide.
func _room(reach: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for up: float in [-TALL_M, 0.0, TALL_M]:
		var middle := _goal + Vector3.UP * (OVER_M + up)
		out.append(middle)
		for i in ROUND:
			out.append(middle + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / ROUND) * reach)
	return out


# The places on the floor that `points` cover from the eye.
func _behind(cam: Camera3D, points: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var eye := cam.global_position
	for point in points:
		var way := point - eye
		var fall := eye.y - _goal.y - MARK_UP
		if way.y < -0.01 and fall > 0.0:
			out.append(eye + way * (fall / -way.y))
	return out
