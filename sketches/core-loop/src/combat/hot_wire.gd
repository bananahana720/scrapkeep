extends RefCounted

# The hot line cuts what the player swings it through: sideways and fast, once for each pass, and never the machine it
# hangs on. A line that only pulls, or lies on a machine, does nothing.

# Sideways speed of the line where it meets the machine, in m/s: from here it cuts, and from there it cuts deepest.
const CUTS_AT := 7.0
const DEEP_AT := 18.0
const DEEP := 2.5
# A machine this far clear of the line can be cut by the next pass.
const CLEAR_M := 0.8

var _passed := {}
var _ball := Vector3.INF
var _anchor := Vector3.INF
var _ball_moves := Vector3.ZERO
var _anchor_moves := Vector3.ZERO


# Once a tick while the line is hooked.
func follow(ball: Vector3, anchor: Vector3, delta: float) -> void:
	if _ball.is_finite() and delta > 0.0:
		_ball_moves = (ball - _ball) / delta
		_anchor_moves = (anchor - _anchor) / delta
	_ball = ball
	_anchor = anchor


func let_go() -> void:
	_passed.clear()
	_ball = Vector3.INF
	_anchor = Vector3.INF
	_ball_moves = Vector3.ZERO
	_anchor_moves = Vector3.ZERO


func forget(id: int) -> void:
	var _was := _passed.erase(id)


# How deep this pass cuts the machine that stands "off" metres from the line at "at": 0 for no cut.
func cut(id: int, at: Vector3, off: float, reach: float) -> float:
	if off > reach:
		if off > reach + CLEAR_M:
			var _was := _passed.erase(id)
		return 0.0
	if _passed.has(id):
		return 0.0
	var share := depth(side_speed(_ball, _anchor, _ball_moves, _anchor_moves, at))
	if share > 0.0:
		_passed[id] = true
	return share


static func depth(speed: float) -> float:
	return 0.0 if speed < CUTS_AT else lerpf(1.0, DEEP, clampf((speed - CUTS_AT) / (DEEP_AT - CUTS_AT), 0.0, 1.0))


# How fast the line moves across itself at the place nearest to "at". Its ball end swings, its hooked end rests.
static func side_speed(ball: Vector3, anchor: Vector3, ball_moves: Vector3, anchor_moves: Vector3, at: Vector3) -> float:
	var line := anchor - ball
	if line.length_squared() < 0.01:
		return 0.0
	var along := clampf((at - ball).dot(line) / line.length_squared(), 0.0, 1.0)
	var moves := ball_moves.lerp(anchor_moves, along)
	return moves.slide(line.normalized()).length()
