extends RefCounted

# The way to a Warden that stands behind rock, as places one can roll to. The goal lamp shows a
# stop until the ball has been inside its box, then the next one. A stop once done stays done, and
# whoever comes in by another way and lands in a later box has done the earlier ones too.

var _stops: Array[Dictionary] = []
var _next := 0


# Rows from the park's layout file: {"at": [x, z], "until": [x_min, z_min, x_max, z_max]}, and "mast": true
# where a lamp on a mast shall stand beside it.
func _init(rows: Array = []) -> void:
	for row in rows:
		var box: Array = row["until"]
		var corner := Vector2(float(box[0]), float(box[1]))
		_stops.append({"at": Vector2(float(row["at"][0]), float(row["at"][1])),
			"until": Rect2(corner, Vector2(float(box[2]), float(box[3])) - corner), "mast": bool(row.get("mast", false))})


# True when the ball has just done a stop.
func pass_by(ball: Vector2) -> bool:
	for i in range(_stops.size() - 1, _next - 1, -1):
		if _stops[i].until.has_point(ball):
			_next = i + 1
			return true
	return false


# The ball went round the next stop by another way.
func skip() -> void:
	_next = mini(_next + 1, _stops.size())


# The Warden is in plain view: no way round is needed any more.
func finish() -> void:
	_next = _stops.size()


# Where to roll now. INF when no stop is left and the Warden is the goal.
func at() -> Vector2:
	return _stops[_next].at if _next < _stops.size() else Vector2.INF


func wants_mast() -> bool:
	return _next < _stops.size() and _stops[_next].mast
