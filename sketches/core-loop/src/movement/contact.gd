extends RefCounted


const REBOUND_WEIGHT := 1.15
const SPRINT_REBOUND_WEIGHT := 1.0
const RESTITUTION := 0.65
const LEAST_BACK := 0.2
# Set so that a straight ram on a lobber, which is lower than the ball, sends it back at a quarter of its speed.
const LEAN_COSTS := 1.9
const VERTICAL_CAP := 1.4
const MIN_CLOSING := 2.0
const STRIKE_DAMAGE := {
	"stomp": [30.0, 1.1],
	"ram": [14.0, 1.3],
	"slam": [0.0, 1.2],
}


static func normal_between(ball_at: Vector3, body_at: Vector3) -> Vector3:
	var offset := ball_at - body_at
	return offset.normalized() if offset.length() > 0.01 else Vector3.UP


static func meets_first(a: Node3D, b: Node3D, ball_at: Vector3, landing) -> bool:
	if (a == landing) != (b == landing):
		return a == landing
	var a_far := ball_at.distance_squared_to(a.global_position)
	var b_far := ball_at.distance_squared_to(b.global_position)
	if a_far != b_far:
		return a_far < b_far
	return b.is_greater_than(a)


static func rebounds(weight: float, heft: float, sprinting: bool) -> bool:
	return weight >= heft * (SPRINT_REBOUND_WEIGHT if sprinting else REBOUND_WEIGHT)


# The share of its speed that a ball gets back from a heavy machine. It meets a low one above the middle and tips it:
# the lower the middle, the less comes back. `toward_ball` points from the machine's middle to the ball's,
# `ground` is the normal of the ground: on a slope a machine is no lower for standing downhill.
static func share_back(toward_ball: Vector3, ground: Vector3) -> float:
	var lean := toward_ball.normalized().dot(ground)
	return maxf(LEAST_BACK, RESTITUTION - LEAN_COSTS * lean * lean)


# `up` is the up of the floor the ball rolls on. The cap keeps it from flying off that floor, and lets it go back up a hill.
static func rebound_velocity(velocity: Vector3, normal: Vector3, jump_speed: float, share := RESTITUTION, up := Vector3.UP) -> Vector3:
	var n := normal.normalized()
	var into := velocity.dot(n)
	if into >= 0.0:
		return velocity
	var out := velocity - n * into * (1.0 + share)
	return out - up * maxf(0.0, out.dot(up) - jump_speed * VERTICAL_CAP)


static func contact_cost(velocity: Vector3, normal: Vector3) -> float:
	return maxf(0.0, -velocity.dot(normal.normalized())) * (1.0 - RESTITUTION)


const KNOCK_REF_SPEED := 27.0
const KNOCK_SPEED_EXP := 0.6
const KNOCK_HEFT_EXP := 0.32
const SOFT_CAP_SPEED := 60.0
const KNOCK_CEILING := 34.0
const LANDING_CEILING := 42.0


static func heft_knock(heft: float) -> float:
	return pow(maxf(heft, 1.0), KNOCK_HEFT_EXP)


static func knock_scale(speed: float, heft: float) -> float:
	return pow(clampf(speed, 0.0, SOFT_CAP_SPEED) / KNOCK_REF_SPEED, KNOCK_SPEED_EXP) * heft_knock(heft)


static func heft_shove(force: float, heft: float) -> float:
	return minf(force * heft_knock(heft), maxf(force, KNOCK_CEILING))


static func ram_knock(base: float, speed: float, heft: float, mult := 1.0) -> float:
	var knock := minf(base * knock_scale(speed, heft), KNOCK_CEILING)
	return minf(knock * mult, LANDING_CEILING) if mult > 1.0 else knock


const BUMP_FLOOR_DOT := 0.45
const BUMP_MIN_SPEED := 9.0
const BUMP_GAP_S := 0.25


static func bump_closing(velocity: Vector3, normal: Vector3) -> float:
	if normal.y > BUMP_FLOOR_DOT:
		return 0.0
	return maxf(0.0, -velocity.dot(normal.normalized()))


const WALL_SLAM_SPEED := 8.0
