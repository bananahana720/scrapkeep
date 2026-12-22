extends RefCounted
# The very old hole as a height field: metres, the floor's low point at the origin, the rim crest at y = 0.
# The bowl is a cone with a rounded bottom, steep enough that a ball falling on its wall keeps its
# speed as it turns downhill. The vent throw is a pure function of the speed it is entered with.

const RIM_R := 110.0
const SLOPE := 0.58
const ROUND_R := 18.0
const FLOOR_Y := -SLOPE * (RIM_R - ROUND_R * 0.5)
const BERM_UP := 0.85
const BERM_W := 9.0
const PLAIN_Y := -14.0
const HALF := 160.0
const STEP := 2.0

# Off the low point: a roll through the middle from any other side carries up the far wall.
const VENT_AT := Vector2(0.0, 22.0)
const VENT_R := 9.0
const VENT_ABOVE := 5.0
const THROW_UP := 108.0
const THROW_CARRY := 0.26
const THROW_FLAT_MIN := 10.0
const THROW_FLAT_MAX := 14.0
# The sideways push of a throw that leans at the way home: enough to put a ball nobody is steering
# down on the gate's slope.
# Metres a leaning throw travels for each metre a second of flat speed, through the air's drag.
const LEAN_CARRY := 4.4

static func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r >= RIM_R:
		var lip := BERM_UP * BERM_W
		if r <= RIM_R + BERM_W:
			return (r - RIM_R) * BERM_UP
		return maxf(PLAIN_Y, lip - (r - RIM_R - BERM_W) * 0.7)
	var y := FLOOR_Y + (SLOPE * r * r / (2.0 * ROUND_R) if r < ROUND_R else SLOPE * (r - ROUND_R * 0.5))
	return y + _ridges(x, z, r)


# Four ridges on the diagonals: the gullies between them are fast lines, and a chord across one jumps.
static func _ridges(x: float, z: float, r: float) -> float:
	if r < 16.0:
		return 0.0
	var crest := maxf(0.0, -cos(4.0 * atan2(x, z)))
	return 7.0 * crest * crest * smoothstep(16.0, 46.0, r) * (1.0 - smoothstep(84.0, 108.0, r))


static func normal(x: float, z: float) -> Vector3:
	var e := 0.5
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


static func floor_point(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


# The vent turns the ball's speed upward. It keeps the heading it was entered on, and always carries
# enough of it sideways that the ball never drops back down the throat.
static func throw_velocity(planar: Vector3, fallback: Vector3) -> Vector3:
	var flat := Vector3(planar.x, 0.0, planar.z)
	var heading := flat.normalized() if flat.length() > 0.5 else fallback.normalized()
	var carry := clampf(flat.length() * THROW_CARRY, THROW_FLAT_MIN, THROW_FLAT_MAX)
	return heading * carry + Vector3.UP * THROW_UP


# The throw that comes down at to, wherever over the vent it starts.
static func lean_velocity(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return flat / LEAN_CARRY + Vector3.UP * THROW_UP
