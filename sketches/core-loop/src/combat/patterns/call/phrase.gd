extends RefCounted

# What a caller plays: one bar of call, two of rows, one of rest. Pure sums, no nodes, so a test can ask it anything.
#
# A ball steers in time, not in metres: from a straight roll it gets about 3 m to the side in half a second and 8.5 m in
# one, at 16 m/s as at 45. So the rows stand apart by the beat at which the ball meets them, and not by a fixed distance.
# A fast ball gets them farther apart, and sees as many of them at once as a slow one.

const OWN_BEAT_S := 0.47
const ROW_MPS := 8.0
const ROW_HALF_M := 16.0
const GAP_HALF_M := 4.0
const PLATE_HALF_M := 1.0
# Low enough to see over one row to the foot of the next, from a lens 4.9 m up.
const PLATE_HIGH_M := 1.7
const POST_HIGH_M := 6.5
# Beats between two rows that the ball meets.
const MEET_BEATS := 2
# A row stands this long before the ball is there. Its outline lies on the ground from the start of the call.
const STANDS_BEATS := 2
# Beats from the start of the call to the first row, for a slow, a quick and a fast ball. Never less than WARN_S.
const WARN_S := 1.6
const FIRST_BEATS := [5, 5, 4]
const QUICK_MPS := 22.0
const FAST_MPS := 36.0
const REST_BEATS := 4
const MOST_ROWS := 3
# The first gap lies so far off the ball's line that a ball that only rolls on is hit.
const FIRST_OFF_M := 6.0
# The next gap is so far from the last. Two of them still share a straight line less than two metres wide: who reads both
# at once needs one turn for the two, who reads one at a time needs two.
const STEP_M := 4.2
const RING_FROM_M := 5.0
const RING_PIECES := 30
const RING_WAYS := 3
const OWN_HALF_M := 12.0
const OWN_MPS := 14.0
const OWN_STEP_M := 9.0
const OWN_LASTS_S := 1.3
const GATE_HALF_M := 17.0
const GATE_TURN := 0.5


# One row, ring or gate. Places are on the ground plane: x and z.
class Bar:
	var id := 0
	var kind := "row"
	var mine := false
	var at := Vector2.ZERO
	var way := Vector2.ZERO
	# Where the middle of its gap lies beside the ball's line.
	var gap := 0.0
	var raise_s := 0.0
	var meet_s := 0.0
	var ends_s := INF
	var turn := 0.0
	var off := PackedVector2Array()
	var along := PackedVector2Array()
	var moves := PackedVector2Array()
	var half := PackedFloat32Array()
	var grows := PackedFloat32Array()
	var tall := PackedFloat32Array()
	var column := PackedInt32Array()
	var ground := PackedFloat32Array()
	var climbs := PackedFloat32Array()
	var gone := PackedByteArray()
	var slots := PackedInt32Array()
	var met := {}
	var owner_id := 0

	func add(offset: Vector2, runs: Vector2, half_m: float, travels: Vector2, high: float, place: int, grow := 0.0) -> void:
		var _a := off.append(offset)
		var _b := along.append(runs)
		var _c := half.append(half_m)
		var _d := moves.append(travels)
		var _e := tall.append(high)
		var _f := column.append(place)
		var _g := grows.append(grow)
		var _h := gone.append(0)

	func centre(i: int, now: float) -> Vector2:
		var t := now - raise_s if now > raise_s else 0.0
		if turn != 0.0:
			return at + off[i].rotated(turn * t)
		return at + off[i] + moves[i] * t

	func tangent(i: int, now: float) -> Vector2:
		return along[i] if turn == 0.0 else along[i].rotated(turn * maxf(0.0, now - raise_s))

	func half_at(i: int, now: float) -> float:
		return half[i] + grows[i] * maxf(0.0, now - raise_s)

	func velocity(i: int, now: float) -> Vector2:
		if turn == 0.0:
			return moves[i]
		return off[i].rotated(turn * maxf(0.0, now - raise_s)).orthogonal() * -turn


static func first_beats(speed: float, beat_s: float) -> int:
	var beats: int = FIRST_BEATS[0] if speed < QUICK_MPS else FIRST_BEATS[1] if speed < FAST_MPS else FIRST_BEATS[2]
	return maxi(beats, ceili(WARN_S / beat_s))


static func meets(i: int, speed: float, beat_s: float) -> float:
	return (first_beats(speed, beat_s) + i * MEET_BEATS) * beat_s


# The gaps of one phrase, beside the ball's line. A stair goes on to one side, a slalom changes it.
static func gaps(how_many: int, dice: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var side := 1.0 if dice.randf() < 0.5 else -1.0
	var at := side * FIRST_OFF_M
	var stair := dice.randf() < 0.3
	for i in how_many:
		var _more := out.append(at)
		var on := side if stair else (-side if i % 2 == 0 else side)
		at = clampf(at + on * STEP_M, -ROW_HALF_M + GAP_HALF_M + 1.0, ROW_HALF_M - GAP_HALF_M - 1.0)
	return out


static func row(at: Vector2, way: Vector2, gap: float, raise_s: float, meet_s: float, missing: Dictionary) -> Bar:
	var bar := Bar.new()
	bar.at = at
	bar.way = way
	bar.gap = gap
	bar.raise_s = raise_s
	bar.meet_s = meet_s
	var side := way.orthogonal()
	var moves := -way * ROW_MPS
	# From each edge of the gap outward, so that the gap is as wide as it says.
	for hand: float in [-1.0, 1.0]:
		var x := gap + hand * (GAP_HALF_M + PLATE_HALF_M)
		var first := true
		while absf(x) <= ROW_HALF_M + PLATE_HALF_M * 0.5:
			var place := column_of(x)
			if not missing.has(place):
				bar.add(side * x, side, PLATE_HALF_M, moves, POST_HIGH_M if first else PLATE_HIGH_M, place)
			first = false
			x += hand * PLATE_HALF_M * 2.0
	return bar


# The eight places a small machine can carry, four metres each.
static func column_of(x: float) -> int:
	return clampi(floori((x + ROW_HALF_M) / 4.0), 0, 7)


# A ring that opens out from the caller, with three ways through. One lies beside the line to the ball.
static func ring(at: Vector2, to_ball: Vector2, gap: float, raise_s: float, meet_s: float, missing: Dictionary) -> Bar:
	var bar := Bar.new()
	bar.kind = "ring"
	bar.at = at
	bar.way = -to_ball.normalized()
	bar.gap = gap
	bar.raise_s = raise_s
	bar.meet_s = meet_s
	var met_r := RING_FROM_M + ROW_MPS * (meet_s - raise_s)
	var way_half := GAP_HALF_M / met_r
	var from := to_ball.angle() + gap / met_r
	var step := TAU / RING_PIECES
	for i in RING_PIECES:
		var angle := from + (i + 0.5) * step
		var nearest := absf(angle_difference(angle, from + roundf((angle - from) / (TAU / RING_WAYS)) * TAU / RING_WAYS))
		var place := floori(i * 8.0 / RING_PIECES)
		if nearest < way_half + step * 0.5 or missing.has(place):
			continue
		var out := Vector2.from_angle(angle)
		var post := nearest < way_half + step * 1.5
		var half_m := RING_FROM_M * tan(step * 0.5)
		bar.add(out * RING_FROM_M, out.orthogonal(), half_m, out * ROW_MPS, POST_HIGH_M if post else PLATE_HIGH_M, place, ROW_MPS * tan(step * 0.5))
	return bar


# A row that turns round a post. It lies square across the ball's line when the ball gets there.
static func gate(at: Vector2, way: Vector2, gap: float, turn: float, raise_s: float, meet_s: float) -> Bar:
	var bar := Bar.new()
	bar.kind = "gate"
	bar.at = at
	bar.way = way
	bar.gap = gap
	bar.raise_s = raise_s
	bar.meet_s = meet_s
	bar.turn = turn
	var side := way.orthogonal().rotated(-turn * (meet_s - raise_s))
	var x := -GATE_HALF_M + PLATE_HALF_M
	while x < GATE_HALF_M:
		var far := absf(absf(x) - absf(gap))
		if far >= GAP_HALF_M + PLATE_HALF_M * 0.9:
			bar.add(side * x, side, PLATE_HALF_M, Vector2.ZERO, POST_HIGH_M if far < GAP_HALF_M + PLATE_HALF_M * 2.9 else PLATE_HIGH_M, column_of(x))
		x += PLATE_HALF_M * 2.0
	return bar


# The rows of one call, for a ball at `ball` that rolls `speed` along `way`. `hand` of -1 mirrors them.
static func rows(ball: Vector2, way: Vector2, speed: float, beat_s: float, dice: RandomNumberGenerator, missing := {}, most := MOST_ROWS, hand := 1.0) -> Array[Bar]:
	var out: Array[Bar] = []
	var lanes := gaps(most, dice)
	for i in most:
		var meet_s := meets(i, speed, beat_s)
		var stands_s := STANDS_BEATS * beat_s
		out.append(row(ball + way * (speed * meet_s + ROW_MPS * stands_s), way, lanes[i] * hand, meet_s - stands_s, meet_s, missing))
	return out


# A row of the player's own: whole, smooth, and it runs on the way the machine was thrown.
static func own_row(at: Vector2, way: Vector2, raise_s: float) -> Bar:
	var bar := Bar.new()
	bar.mine = true
	bar.at = at
	bar.way = way
	bar.raise_s = raise_s
	bar.meet_s = raise_s
	var side := way.orthogonal()
	var x := -OWN_HALF_M + PLATE_HALF_M
	while x < OWN_HALF_M:
		bar.add(side * x, side, PLATE_HALF_M, way * OWN_MPS, PLATE_HIGH_M, column_of(x))
		x += PLATE_HALF_M * 2.0
	return bar
