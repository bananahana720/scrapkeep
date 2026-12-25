extends RefCounted

# A ramp in the Mind's hall gives way to a ball that would run into its side or its back: it snaps down into the floor
# before the ball is there, and comes up again once the ball is clear. From its foot, along it, it stays a ramp.
# It reads the ball and never writes to it.

# It drops when the ball would meet it within this time, and is down a little sooner.
const LOOK_S := 0.2
const DROP_S := 0.13
const RISE_S := 0.6
const LOOK_STEPS := 24
const BALL_R := 1.0
# Lower than this it lies flush and takes no speed.
const FLUSH_M := 0.1
# A ball that comes this much along the ramp keeps its speed on it, wherever it rolls on.
const ALONG := 0.95
# A ball this little sunk into the slope still rolls on top of it.
const ON_TOP_M := 0.3
const CREEP := 0.3

# How far down it is: 0 stands, 1 is under the floor.
var down := 0.0


# `at` and `velocity` are the ball's, seen from the ramp's own axle: x out along it, y up. `height` gives the ramp's
# height above the floor for a point on it, and nothing where there is no ramp. `clear`: the ball is well off it.
func step(delta: float, at: Vector3, velocity: Vector3, height: Callable, clear: bool) -> void:
	if (down > 0.0 and not clear) or meets_side(at, velocity, height):
		down = move_toward(down, 1.0, delta / DROP_S)
	else:
		down = move_toward(down, 0.0, delta / RISE_S)


func stands() -> bool:
	return down <= 0.0


static func meets_side(at: Vector3, velocity: Vector3, height: Callable) -> bool:
	var going := Vector3(velocity.x, 0.0, velocity.z)
	if going.length() < CREEP or _touches(at, height):
		return false
	var way := going.normalized()
	for i in LOOK_STEPS + 1:
		var there := at + going * (LOOK_S * i / LOOK_STEPS)
		var up := 0.0
		for beside: float in [-0.7, 0.0, 0.7]:
			up = maxf(up, height.call(there + (way + way.cross(Vector3.UP) * beside).normalized() * BALL_R))
		if up > FLUSH_M:
			return there.y - BALL_R < up - FLUSH_M * 0.5 and way.dot(Vector3.LEFT) < ALONG
		if height.call(there) > 0.0:
			return false
	return false


# The ball is on it already.
static func _touches(at: Vector3, height: Callable) -> bool:
	var under: float = height.call(at)
	return under > 0.0 and at.y - BALL_R > under - ON_TOP_M
