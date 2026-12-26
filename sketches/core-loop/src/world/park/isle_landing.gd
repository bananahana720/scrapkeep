extends RefCounted

# Where the mountain comes down after the last blow: before the ball, beside its way, where its pilot looks, on the bowl's
# ground and off what stands there. It only reckons. `isle_rig.gd` asks again and again while the mountain comes.

# So near the ball it should stand, and never nearer.
const NEAR_M := 36.0
const LEAST_M := 25.0
# Near the rim there is less room: then it may come this near, and this near to the ball's way.
const LEAST_AT_RIM_M := 21.0
const BESIDE_AT_RIM_M := 15.0
const FARTHEST_M := 89.0
# So far beside the ball's way the ball cannot meet it.
const BESIDE_M := 17.0
# The lens is so far behind the ball. It sees so many degrees to each side at rest, and best what is within the first.
const LENS_BACK_M := 9.0
const SEES_DEG := 43.0
const SEES_WELL_DEG := 30.0
# The bowl's ground reaches so far from its middle. Then it falls off into the sky.
const BOWL_M := 186.0
# The two winches, the two big wheels with their posts, the balloons, the loom and the gates: where, and how wide (x, z, m).
const STANDS_THERE: Array[Vector3] = [Vector3(-122, 405, 34), Vector3(158, 562, 34), Vector3(-140, 492, 27), Vector3(-162, 496, 32),
		Vector3(80, 650, 27), Vector3(103, 645, 32), Vector3(-32, 400, 24), Vector3(32, 360, 24), Vector3(-70, 455, 34), Vector3(0, 668, 40)]
# A ball that heads so straight for the gates gets the road, this far before the ball and so far beside the middle.
const TO_THE_GATES := 0.7
const ROAD_AHEAD_M := 46.0
const ROAD_BESIDE_M := 19.0
# Farther off than this it is too small to be worth the road.
const ROAD_MOST_M := 65.0
const ROAD_FROM := Vector2(45.0, 116.0)
const ROAD_WIDE_M := 38.0
# A ball that nobody drives loses this share of its way each second. Slower than this it lies there.
const SLOWS := 0.03
const ROLLS_MPS := 4.0
# It stays where it was meant to go as long as nothing is that much better.
const KEEPS := 7.0
# A pilot who turns may turn on or stop: the mountain comes down between the two, at most so far round.
const TURNS_ON := 0.5
const TURNS_MOST_DEG := 50.0


# Where the ball will be `left` seconds from now.
static func ball_then(ball: Vector3, v: Vector3, left: float) -> Vector3:
	return ball + v.slide(Vector3.UP) * left * (1.0 - SLOWS * left)


# Is that place in the bowl, clear, off the ball's way and in sight of a pilot who looks along `look`?
static func fits(at: Vector3, there: Vector3, way: Vector3, look: Vector3, middle: Vector3, sees_deg := SEES_DEG, at_rim := false) -> bool:
	var off := (at - there).slide(Vector3.UP)
	if off.length() < (LEAST_AT_RIM_M if at_rim else LEAST_M) or (at - middle).slide(Vector3.UP).length() > BOWL_M or sees(at, there, look) > sees_deg:
		return false
	if way != Vector3.ZERO and off.dot(way) > -5.0 and absf(off.dot(way.cross(Vector3.UP))) < (BESIDE_AT_RIM_M if at_rim else BESIDE_M):
		return false
	for row in STANDS_THERE:
		if Vector2(at.x - row.x, at.z - row.y).length() < row.z:
			return false
	return true


# How many degrees beside the middle of the picture it is.
static func sees(at: Vector3, there: Vector3, look: Vector3) -> float:
	return rad_to_deg((at - there + look * LENS_BACK_M).slide(Vector3.UP).angle_to(look))


# {"at": where, "road": does it stand beside the road to the gates, "good": does it fit}. When nothing fits, because the
# ball leaves the bowl, it is the place in the bowl that is nearest to what the pilot looks at. `was` is what it said the
# last time, `turns` how fast the pilot turns (rad/s), `sees_deg` how far to each side the lens sees now.
static func choose(ball: Vector3, v: Vector3, look: Vector3, left: float, middle: Vector3, was := Vector3.INF, turns := 0.0, sees_deg := SEES_DEG) -> Dictionary:
	var on := clampf(turns * left * TURNS_ON, -deg_to_rad(TURNS_MOST_DEG), deg_to_rad(TURNS_MOST_DEG))
	var there := ball_then(ball, v.rotated(Vector3.UP, on * 0.5), left)
	var way := v.slide(Vector3.UP).normalized().rotated(Vector3.UP, on) if v.slide(Vector3.UP).length() > ROLLS_MPS else Vector3.ZERO
	look = look.rotated(Vector3.UP, on)
	if look == Vector3.ZERO:
		look = way if way != Vector3.ZERO else Vector3.BACK
	var best := {"at": Vector3.INF, "road": false, "good": false}
	var least := INF
	var to := way if way != Vector3.ZERO else look
	if to.z > TO_THE_GATES:
		var along := there.z + ROAD_AHEAD_M - middle.z
		var crosses := ball.x - middle.x + to.x / to.z * (middle.z + along - ball.z)
		if absf(crosses) < ROAD_WIDE_M and along < ROAD_FROM.y + ROAD_AHEAD_M * 0.35:
			for side: float in [-signf(crosses) if crosses != 0.0 else 1.0, signf(crosses) if crosses != 0.0 else -1.0]:
				var at := middle + Vector3(ROAD_BESIDE_M * side, 0.0, clampf(along, ROAD_FROM.x, ROAD_FROM.y))
				# The gates themselves are what the road leads to.
				var off := (at - there).slide(Vector3.UP).length()
				if off >= LEAST_M and off <= ROAD_MOST_M and sees(at, there, look) <= sees_deg:
					return {"at": at, "road": true, "good": true}
	var places: Array[Vector3] = []
	if was.is_finite():
		places.append(was)
	for far in range(int(LEAST_AT_RIM_M) + 1, int(FARTHEST_M), 5):
		for deg in range(-int(sees_deg) - 15, int(sees_deg) + 16, 5):
			places.append(there + look.rotated(Vector3.UP, deg_to_rad(deg)) * far)
	for at_rim: bool in [false, true]:
		if best.good:
			break
		for at in places:
			if not fits(at, there, way, look, middle, sees_deg, at_rim):
				continue
			var cost := absf((at - there).slide(Vector3.UP).length() - NEAR_M) + maxf(0.0, sees(at, there, look) - SEES_WELL_DEG)
			cost -= KEEPS if at == was else 0.0
			if cost < least:
				least = cost
				best = {"at": at, "road": false, "good": true}
	return best if best.good else {"at": _last_resort(there, look, middle), "road": false, "good": false}


static func _last_resort(there: Vector3, look: Vector3, middle: Vector3) -> Vector3:
	var best := middle
	var least := INF
	for ring in range(1, 9):
		for k in ring * 6:
			var at := middle + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / (ring * 6)) * BOWL_M * ring / 8.0
			if (at - there).slide(Vector3.UP).length() < LEAST_M or STANDS_THERE.any(func(row: Vector3) -> bool: return Vector2(at.x - row.x, at.z - row.y).length() < row.z):
				continue
			var cost := sees(at, there, look) + 0.3 * (at - there).slide(Vector3.UP).length()
			if cost < least:
				least = cost
				best = at
	return best
