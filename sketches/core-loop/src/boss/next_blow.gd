extends RefCounted

# What a boss says for the mark at the edge of the picture (edge_markers.gd).

const Hazard := preload("res://src/boss/hazard.gd")


# The next blow that hits a ball which keeps its way: where it comes from, and how near it is, 0 to 1. It stays near until
# the blow has run up to the ball. Empty when none will.
static func on(marks: Array, ball: Vector3, velocity: Vector3) -> Dictionary:
	var least := INF
	var next: Hazard = null
	for mark: Hazard in marks:
		var left := mark.seconds_until_live()
		var lands := mark.state == Hazard.WARN and (mark.contains(ball) or mark.contains(ball + velocity * left))
		if mark.is_hostile() and left < least and (lands or mark.still_comes_to(ball)):
			least = left
			next = mark
	return {"at": next.threat_at(), "share": next.warn_fraction()} if next != null else {}
