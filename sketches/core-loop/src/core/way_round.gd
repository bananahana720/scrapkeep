extends RefCounted

# A side place whose straight way to the goal runs into a wall. While the ball is in one, the goal lamp shows its open
# end, then the goal again. A goal on the ball's own side of the wall needs no way round.

# A ball that has been shown the way keeps it until it is this far out of the place, so that the lamp never jumps to and
# fro where the straight way opens and closes again. Only another goal, well clear of the wall, ends it before.
const HOLD_M := 6.0
const CLEAR_M := 20.0

var _rows: Array[Dictionary] = []
var _held := -1
var _goal := Vector2.INF


# Rows as src/world/lock_rows.gd holds them: {"at": Vector2, "from": Rect2, "wall": Rect2}, the first that fits counts.
# "past": a place on the way to the goal that whoever is here has behind them.
func _init(rows: Array = []) -> void:
	_rows.assign(rows)


# Where to roll from here on the way to `goal`. INF where the straight way will do.
func step(ball: Vector2, goal: Vector2) -> Vector2:
	if _held >= 0:
		var moved := goal.distance_to(_goal) > HOLD_M
		if not _rows[_held].from.grow(HOLD_M).has_point(ball) or (moved and not _crosses(_rows[_held].wall.grow(CLEAR_M), ball, goal)):
			_held = -1
	if _held < 0:
		_held = _rows.find_custom(func(row: Dictionary) -> bool: return _fits(row, ball, goal))
		_goal = goal
	return _rows[_held].at if _held >= 0 else Vector2.INF


# The place the ball has behind it here, INF for none.
func past() -> Vector2:
	return _rows[_held].get("past", Vector2.INF) if _held >= 0 else Vector2.INF


static func _fits(row: Dictionary, ball: Vector2, goal: Vector2) -> bool:
	return row.from.has_point(ball) and _crosses(row.wall, ball, goal)


static func _crosses(wall: Rect2, from: Vector2, to: Vector2) -> bool:
	if wall.has_point(from) or wall.has_point(to):
		return true
	var corners := [wall.position, Vector2(wall.end.x, wall.position.y), wall.end, Vector2(wall.position.x, wall.end.y)]
	return range(4).any(func(i: int) -> bool: return Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4]) != null)
