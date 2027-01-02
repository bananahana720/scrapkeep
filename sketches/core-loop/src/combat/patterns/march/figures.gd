extends RefCounted

# Where every machine of a marching figure stands on every beat: plain sums, no state. "across" is to the right of the way
# the ball comes, "along" is the way it rolls. Every figure lives in the same eight beats, so one rule reads them all:
# on the first two the blades are up and everybody turns, on the other six they are down and everybody steps.

const CYCLE := 8
const RAISED := 2
const STEP_M := 2.5
const STEPS := CYCLE - RAISED

enum { FILES, WHEEL, COMBS, RING }

const NAMES: Array[String] = ["files", "wheel", "combs", "ring"]
const MANY: Array[int] = [80, 40, 48, 36]
const ROW: Array[int] = [16, 10, 6, 12]

const FILE_PITCH_M := 12.5
const RANK_M := 6.0
const ABREAST := 4
const ABREAST_M := 2.1
const SPOKES := 4
const SPOKE_MANY := 10
const SPOKE_FROM_M := 5.0
const SPOKE_STEP_M := 2.3
const SPOKE_TURN := 0.16
const COMB_PITCH_M := 16.0
const COMB_RANK_M := 3.6
const RING_OUT_M := 24.0
const RING_ARC := 1.45


static func blades_down(beat: int) -> bool:
	return posmod(beat, CYCLE) >= RAISED


## Across, along and the way the blade looks (0 is along, a quarter turn is across).
static func post(figure: int, i: int, beat: int) -> Vector3:
	var k := posmod(beat, CYCLE)
	var back := (posmod(beat, CYCLE * 2) >= CYCLE)
	var steps := maxi(0, k - RAISED + 1)
	var gone := STEPS - steps if back else steps
	match figure:
		WHEEL:
			return _wheel(i, gone, back)
		COMBS:
			return _comb(i, gone, back)
		RING:
			return _ring(i, gone, back)
	return _file(i, gone, back)


static func _file(i: int, gone: int, back: bool) -> Vector3:
	@warning_ignore("integer_division")
	var block := i / 16
	@warning_ignore("integer_division")
	var rank := (i % 16) / ABREAST
	var side := -1.0 if block % 2 == 0 else 1.0
	return Vector3((block - 2) * FILE_PITCH_M + (i % ABREAST - 1.5) * ABREAST_M,
		(rank - 1.5) * RANK_M + side * (gone - STEPS * 0.5) * STEP_M, PI if (side < 0.0) != back else 0.0)


static func _wheel(i: int, gone: int, back: bool) -> Vector3:
	@warning_ignore("integer_division")
	var angle := TAU * (i / SPOKE_MANY) / SPOKES + gone * SPOKE_TURN
	var out := SPOKE_FROM_M + (i % SPOKE_MANY) * SPOKE_STEP_M
	return Vector3(sin(angle) * out, cos(angle) * out, angle + PI * (-0.5 if back else 0.5))


static func _comb(i: int, gone: int, back: bool) -> Vector3:
	var side := 1.0 if i < 24 else -1.0
	var n := i % 24
	@warning_ignore("integer_division")
	return Vector3((n / 6 - 1.5) * COMB_PITCH_M + side * (gone - STEPS * 0.5) * STEP_M,
		(n % 6 - 2.5) * COMB_RANK_M + side * COMB_RANK_M * 0.25, PI * 0.5 if (side > 0.0) != back else PI * -0.5)


static func _ring(i: int, gone: int, back: bool) -> Vector3:
	@warning_ignore("integer_division")
	var angle := TAU * (i / 12) / 3.0 + PI + (i % 12 - 5.5) / 11.0 * RING_ARC
	var out := RING_OUT_M - gone * STEP_M
	return Vector3(sin(angle) * out, cos(angle) * out, angle + (0.0 if back else PI))


## Which file, spoke, tooth or arc a machine belongs to: what falls together.
static func row_of(figure: int, i: int) -> int:
	@warning_ignore("integer_division")
	return i / ROW[figure]
