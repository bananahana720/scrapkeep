extends RefCounted
# The way of the great ball to and fro in a round groove, as rows for great_path.gd, from one row of crew_defs.gd ROUNDS. It
# rolls a whole number of its own turns each way, so at both ends it settles on its flat side, stands, and rolls back.

const GreatBall := preload("res://src/world/great_ball.gd")

# Two points of the way are this far apart, as a part of one turn.
const PARTS := 24


# `height` is the ground's at x, z. Zero degrees is +z, 90 is +x.
static func rows(round_row: Dictionary, height: Callable) -> Array:
	var there := []
	var count: int = int(round_row.turns) * PARTS
	for i in count + 1:
		var turn := _start(round_row) + _part(round_row) * i
		var x: float = round_row.at.x + sin(turn) * round_row.radius_m  # gone-name-ok
		var z: float = round_row.at.y + cos(turn) * round_row.radius_m  # gone-name-ok
		there.append([x, float(height.call(x, z)), z, _speed(round_row, minf(i, count - i) * GreatBall.TURN_M / PARTS)])
	var back := there.slice(0, -1)
	back.reverse()
	return there + back


# Slow to nothing over its last metres, evenly, and off again.
static func _speed(round_row: Dictionary, from_end: float) -> float:
	var least: float = round_row.least
	var full: float = round_row.speed
	return minf(full, sqrt(least * least + (full * full - least * least) * from_end / float(round_row.slows_m)))


static func _part(round_row: Dictionary) -> float:
	return 2.0 * asin(GreatBall.TURN_M / PARTS / (2.0 * float(round_row.radius_m)))  # gone-name-ok


static func _start(round_row: Dictionary) -> float:
	return deg_to_rad(round_row.middle_deg) - _part(round_row) * int(round_row.turns) * PARTS * 0.5


# How many metres along the way there that bearing is.
static func metre(round_row: Dictionary, deg: float) -> float:
	return (deg_to_rad(deg) - _start(round_row)) / _part(round_row) * GreatBall.TURN_M / PARTS
