extends RefCounted

# Where the glove strikes while the Mind stands open: never on the way in that the fight asks for, always on the one that
# does not work, nearest to where the ball is going. So the red shows the way too. Flat, seen from the clock's middle.

const MindGuard := preload("res://src/boss/mind_guard.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")

# All ways in meet at the machine, so a strike begins this far out. Between and on the ramps it ends before their foot.
const FROM_R := 6.5
const TO_R := 20.0
const MOUTH_R := MindRoom.KICK_OUT + 2.0
# Here the ball touches the machine.
const MEETS_R := 3.4
# The middle of a strike keeps this far from a way in: half its width, and the ball with a little room.
const CLEAR := MindAttacks.SLAP_HALF + 1.6
# A ball picks a ramp or a gap no further round than this.
const PICKS := deg_to_rad(60.0)
# With no way covered the strike lands so far beside the straight line, ahead of a ball that rolls on round the clock.
const BESIDE := Vector2(deg_to_rad(65.0), deg_to_rad(110.0))


# The strike as {"way", "near", "far"}, for a ball at `ball` that would be at `there` when it lands. `ramps` are the ways
# out to the ramps that stand. Empty when no place is clear.
static func strike(cover: String, ball: Vector2, there: Vector2, ramps: Array[Vector2]) -> Dictionary:
	if cover == "" or ramps.is_empty():
		var turn := ball.angle_to(there)
		var side := 1.0 if turn >= 0.0 else -1.0
		return {"way": ball.normalized().rotated(side * clampf(absf(turn), BESIDE.x, BESIDE.y)), "near": FROM_R, "far": MindAttacks.SLAP_REACH}
	var places := ramps.duplicate() if cover == MindGuard.TOP else gaps(ramps)
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return absf(there.angle_to(a)) < absf(there.angle_to(b)))
	var asked := ways_in(cover, ball, ramps)
	for way: Vector2 in places:
		if asked.all(func(line: PackedVector2Array) -> bool: return apart(line, way * FROM_R, way * TO_R) >= CLEAR):
			return {"way": way, "near": FROM_R, "far": TO_R}
	return {}


# The lines a ball at `ball` takes when it does as it is told: straight in, over a ramp, or in between two.
static func ways_in(cover: String, ball: Vector2, ramps: Array[Vector2]) -> Array[PackedVector2Array]:
	var straight := PackedVector2Array([ball, ball.normalized() * MEETS_R])
	if cover == "" or ramps.is_empty():
		return [straight]
	var out: Array[PackedVector2Array] = []
	if cover == MindGuard.SIDES:
		for ramp in ramps:
			if absf(ball.angle_to(ramp)) <= PICKS:
				out.append(PackedVector2Array([ball, ramp * MEETS_R] if _before(ball, ramp) else [ball, ramp * MOUTH_R, ramp * MEETS_R]))
		return out
	if ramps.all(func(ramp: Vector2) -> bool: return apart(straight, ramp * MindRoom.KICK_IN, ramp * MindRoom.KICK_OUT) > MindRoom.KICK_HALF + MindRoom.KICK_UP):
		return [straight]
	for gap in gaps(ramps):
		if absf(ball.angle_to(gap)) <= PICKS:
			out.append(PackedVector2Array([ball, gap * minf(ball.length(), MOUTH_R), gap * MEETS_R]))
	return out


# The flat floor halfway between each two ramps.
static func gaps(ramps: Array[Vector2]) -> Array[Vector2]:
	var ring := ramps.duplicate()
	ring.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.angle() < b.angle())
	var out: Array[Vector2] = []
	for i in ring.size():
		var turn := fposmod(ring[(i + 1) % ring.size()].angle() - ring[i].angle(), TAU)
		out.append(ring[i].rotated((turn if turn > 0.0 else TAU) * 0.5))
	return out


# Metres between a line and the stretch from `a` to `b`.
static func apart(line: PackedVector2Array, a: Vector2, b: Vector2) -> float:
	var least := INF
	for i in line.size() - 1:
		var near := Geometry2D.get_closest_points_between_segments(line[i], line[i + 1], a, b)
		least = minf(least, near[0].distance_to(near[1]))
	return least


# Whether the ball is on the ramp or straight before it.
static func _before(ball: Vector2, ramp: Vector2) -> bool:
	return ball.dot(ramp) >= MindRoom.KICK_IN and absf(ball.dot(ramp.orthogonal())) <= MindRoom.KICK_HALF
