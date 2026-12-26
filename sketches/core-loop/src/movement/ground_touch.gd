extends RefCounted

# How a park's ground takes the ball. It gives no bounce to a ball that rolls: at every crease the ball would hop a little
# and lose its hold. A ball that falls onto it still hops.

# A fall faster than this hops.
const FALLS_MPS := 4.0
# The fall is spent once the ball goes into the ground slower than this.
const SPENT_MPS := 1.0
# As much as the ball itself bounces (rigid_ball.gd), and no more: loose scrap that bounces harder still does a little.
const ABSORBS := 0.25

static var _ground: PhysicsMaterial = null


# The one material that all ground bodies of the parks share.
static func material() -> PhysicsMaterial:
	if _ground == null:
		_ground = PhysicsMaterial.new()
		_ground.absorbent = true
		_ground.bounce = ABSORBS
	return _ground


static func meet(grounded: bool, velocity: Vector3, normal: Vector3) -> void:
	var hops := material().bounce == 0.0
	if not grounded:
		hops = velocity.y < -FALLS_MPS
	elif hops:
		# The ground counts as met a step before the ball touches it: the hop stays until the fall is spent.
		hops = velocity.dot(normal) < -SPENT_MPS
	var takes := 0.0 if hops else ABSORBS
	if material().bounce != takes:
		material().bounce = takes


static func reset_for_tests() -> void:
	_ground = null
