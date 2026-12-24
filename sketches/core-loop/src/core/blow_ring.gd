extends RefCounted

# The one ring of a blow. A blow sets off several effects and each could draw a ring, so whoever
# draws one asks here first and says how to take its ring away again: of the rings asked for at
# one place in one moment, only the widest stays.

const Palette := preload("res://src/core/palette.gd")

# A ring is cream with a hint of the colour of what drew it.
const CREAM_SHARE := 0.75
const SAME_S := 0.08
const SAME_M := 3.0

static var _rings: Array[Dictionary] = []


static func colour(own: Color) -> Color:
	return Color(own.lerp(Palette.LEDGER_CREAM, CREAM_SHARE), own.a)


# False when a ring at least as wide already stands there, and the caller draws none.
static func take(at: Vector3, radius: float, drop: Callable) -> bool:
	var now := Engine.get_physics_frames()
	var window := ceili(SAME_S * Engine.physics_ticks_per_second)
	_rings = _rings.filter(func(ring: Dictionary) -> bool: return now - int(ring.frame) <= window)
	for ring in _rings:
		if (ring.at as Vector3).distance_to(at) >= SAME_M:
			continue
		if radius <= float(ring.radius):
			return false
		var older: Callable = ring.drop
		if older.is_valid():
			older.call()
		_rings.erase(ring)
		break
	_rings.append({"frame": now, "at": at, "radius": radius, "drop": drop})
	return true


static func reset_for_tests() -> void:
	_rings.clear()
