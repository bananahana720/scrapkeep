extends RefCounted

# What a thing that stands on the ground can stand on. A machine's body walks up to 60 degrees (floor_max_angle); the spawn
# and a loose part hold to the same limit.

const MAX_SLOPE := 1.7320508
const SAMPLE_M := 0.5
const SETTLE_STEP_M := 1.0
const SETTLE_STEPS := 40
# A spawn this far over the ground is held or perched there, not standing on it.
const ALOFT_M := 4.0
# No pack is sent in nearer the ball than this.
const MIN_GAP := 25.0

# Planted by the test that guards this rule, to prove it can fail.
static var test_climbs_anything := false


# The rise of the ground per metre, uphill, at (x, z). `ground` takes x and z.
static func uphill(ground: Callable, x: float, z: float) -> Vector2:
	return Vector2(float(ground.call(x + SAMPLE_M, z)) - float(ground.call(x - SAMPLE_M, z)),
		float(ground.call(x, z + SAMPLE_M)) - float(ground.call(x, z - SAMPLE_M))) / (2.0 * SAMPLE_M)


static func too_steep(ground: Callable, x: float, z: float) -> bool:
	return not test_climbs_anything and uphill(ground, x, z).length() > MAX_SLOPE


# A place to stand at or downhill of `at`, at the same height over the ground, that `allowed` takes. None: `at` itself.
static func settle(ground: Callable, at: Vector3, allowed: Callable) -> Vector3:
	var over := at.y - float(ground.call(at.x, at.z))
	if over > ALOFT_M or not too_steep(ground, at.x, at.z):
		return at
	var spot := Vector2(at.x, at.z)
	var down := Vector2.ZERO
	for i in SETTLE_STEPS:
		var steep := too_steep(ground, spot.x, spot.y)
		if not steep:
			var there := Vector3(spot.x, float(ground.call(spot.x, spot.y)) + maxf(over, 0.0), spot.y)
			if allowed.call(there):
				return there
		# Down the slope, and straight on where the ground is level.
		var up := uphill(ground, spot.x, spot.y)
		if up.length_squared() > 0.000001:
			down = -up.normalized()
		spot += down * SETTLE_STEP_M
	return at
