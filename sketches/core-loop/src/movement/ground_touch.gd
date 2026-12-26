extends RefCounted

# How a park's ground takes the ball. It gives no bounce to a ball that rolls: at every crease the ball would hop a little
# and lose its hold. A ball that falls onto it still hops. The parks' rock walls are part of the same ground: a face that
# the ball is about to meet from the side gives its bounce back.

# A fall faster than this hops.
const FALLS_MPS := 4.0
# The fall is spent once the ball goes into the ground slower than this.
const SPENT_MPS := 1.0
# As much as the ball itself bounces (rigid_ball.gd), and no more: loose scrap that bounces harder still does a little.
const ABSORBS := 0.25
# A face lies under the ball as long as its normal rises this much (37 degrees), and is a wall from the second on (60
# degrees). Between the two the bounce grows evenly.
const GROUND_DOT := 0.8
const WALL_DOT := 0.5

static var _ground: PhysicsMaterial = null
static var _falls := false


# The one material that all ground bodies of the parks share.
static func material() -> PhysicsMaterial:
	if _ground == null:
		_ground = PhysicsMaterial.new()
		_ground.absorbent = true
		_ground.bounce = ABSORBS
	return _ground


# `ahead` is how much the normal of the steepest face rises that the ball meets in the coming step, 1 without any.
static func meet(grounded: bool, velocity: Vector3, normal: Vector3, ahead: float) -> void:
	if not grounded:
		_falls = velocity.y < -FALLS_MPS
	elif _falls:
		# The ground counts as met a step before the ball touches it: the hop stays until the fall is spent.
		_falls = velocity.dot(normal) < -SPENT_MPS
	var takes := 0.0 if _falls else ABSORBS * clampf(inverse_lerp(WALL_DOT, GROUND_DOT, ahead), 0.0, 1.0)
	if material().bounce != takes:
		material().bounce = takes


static func reset_for_tests() -> void:
	_ground = null
	_falls = false
