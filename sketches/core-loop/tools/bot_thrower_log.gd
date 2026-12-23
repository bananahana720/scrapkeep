extends RefCounted

# How a stage's throwers were found, by id: each time the ball comes into a thrower's reach counts once, as lit or as
# dark. `row` is live: the stage's record may keep it at once.

# The ball has left when it is this far outside the reach.
const LEFT_M := 4.0

var row := {}
var _inside := {}


func start() -> Dictionary:
	row = {}
	_inside = {}
	return row


func look(thrower: String, outside_m: float, lit: bool) -> void:
	if _inside.get(thrower, false):
		_inside[thrower] = outside_m <= LEFT_M
		return
	if outside_m > 0.0:
		return
	_inside[thrower] = true
	if not row.has(thrower):
		row[thrower] = {"lit": 0, "dark": 0}
	row[thrower]["lit" if lit else "dark"] += 1
