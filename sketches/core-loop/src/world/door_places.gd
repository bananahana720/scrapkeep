extends RefCounted

# A crew comes out of one door. Each machine walks on to a place of its own beyond it, clear of whoever
# stands there already or is on the way, a later wave included.

const FIRST_M := 4.0
const ROW_M := 2.4
const ROWS := 6
const SIDES := 3
# How long the walk to the first row takes. Further rows take longer at the same pace.
const WALK_S := 0.65


# The nearest free place, or the one with the most room when all are taken. `machines` are units of the enemy group.
static func beyond(unit: Node3D, door: Vector3, forward: Vector3, machines: Array) -> Vector3:
	var side := Vector3(-forward.z, 0.0, forward.x)
	var best := door + forward * FIRST_M
	var most := -INF
	for row in ROWS:
		for step in SIDES * 2 + 1:
			var off := ceilf(step * 0.5) * (1.0 if step % 2 else -1.0)
			var spot := door + forward * (FIRST_M + row * ROW_M) + side * off * ROW_M
			var room := _room(unit, spot, machines)
			if room >= 0.0:
				return spot
			if room > most:
				most = room
				best = spot
	return best


static func walk_seconds(door: Vector3, spot: Vector3) -> float:
	return WALK_S * Vector2(spot.x - door.x, spot.z - door.z).length() / FIRST_M


# What is left between two bodies side by side. Below zero they would stand inside each other.
static func _room(unit: Node3D, spot: Vector3, machines: Array) -> float:
	var least := INF
	for other in machines:
		if other == unit or not is_instance_valid(other) or not other.has_method("stands_at") or other.is_dead():
			continue
		var there: Vector3 = other.stands_at()
		least = minf(least, Vector2(there.x - spot.x, there.z - spot.z).length() - float(other.radius) - float(unit.radius))
	return least
