extends AnimatableBody3D
# The great ball's body, the same one on its round and on its climb, and what a hook does on it. The line sits on its
# skin and goes round with it. Thrown at the back of its tread, it lifts whoever holds it and lets go near the top.
# Thrown anywhere else it runs into the chain hole on that side, in the middle of the turning, and is towed along.

const Augments := preload("res://src/movement/augments.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")

# With the speed the ball flies on with. Whoever owns the ball applies it.
signal let_go(velocity: Vector3)

const RADIUS := 8.0
# The part of its width, from the middle, that counts as tread.
const TREAD := 0.55
const HOLE := Vector3(RADIUS, 0.0, 0.0)
# The line lets go when its spot has come this high over the middle, as a share of the radius.
const LET_GO := 0.9
# Slower than this it lifts nobody, so the line holds the chain hole.
const LIFT_FROM := 4.0
# The skin comes over the top twice as fast as the ball rolls. What is more than this share of its speed becomes height,
# enough at full speed to fly over it. Nobody leaves slower than they came.
const LIFT_ON := 1.25
const LIFT_UP := 27.0
const LIFT_FULL := 20.0
# In front of its middle, low and this near its skin, a line would only pull you under it.
const UNDER_M := 2.0
const UNDER_NEAR_M := 5.0

# Kept clear of the most a solid may strike with, for the little it turns aside as it rolls.
const SKIN_MOST := SolidWatch.MOST_MPS - 2.0

# Its look and the spots a line holds. They turn as fast as it rolls, and the solid may turn more slowly.
var skin := Node3D.new()
var way := Vector3.BACK
var speed := 0.0
var _spot := HOLE
var _lifts := false
var _came := 0.0
var _fresh := false
var _turn := 0.0
# How far the solid has stayed behind what is seen.
var _slip := 0.0


func _init() -> void:
	sync_to_physics = false
	var shape := CollisionShape3D.new()
	var round_shape := SphereShape3D.new()
	round_shape.radius = RADIUS
	shape.shape = round_shape
	add_child(shape)
	add_child(skin)
	add_to_group(Augments.ANCHOR_GROUP)
	add_to_group(Augments.WORLD_ANCHOR_GROUP)


# Where it is this tick. `along` and `fast` are the way it rolls and how fast, `turn` how far it is turned. `back` when it rolls
# back the way it came: it does not turn round for that, it only turns the other way.
func carry(at: Vector3, along: Vector3, fast: float, turn: float, back := false) -> void:
	way = along
	speed = fast
	# Its top comes over twice as fast as it rolls, and would fling whoever lands there. The solid is the same all round,
	# so at such a speed it turns more slowly than the stone that is seen. The line stays on what is seen.
	if is_inside_tree():
		var step := wrapf(turn - _turn, -PI, PI)
		var most := maxf(0.0, SKIN_MOST - fast) / RADIUS * get_physics_process_delta_time()
		if fast * 2.0 > SKIN_MOST:
			_slip = wrapf(_slip + step - clampf(step, -most, most), -PI, PI)
		_turn = turn
	global_transform = Transform3D(posture(along, turn - _slip, back), at)
	skin.global_basis = posture(along, turn, back)


static func posture(along: Vector3, turn: float, back := false) -> Basis:
	var side := Vector3.UP.cross(-along if back else along).normalized()
	return Basis(side, Vector3.UP, side.cross(Vector3.UP)) * Basis(Vector3.RIGHT, -turn if back else turn)


# With `from`, the hook bites here. Without, where the bitten spot is now.
func anchor_point(point: Vector3, from = null) -> Vector3:
	if from is Vector3:
		_bite(point)
	return skin.to_global(_spot)


func anchor_velocity() -> Vector3:
	var off := skin.to_global(_spot) - global_position
	return way * speed + Vector3.UP.cross(way).normalized().cross(off) * (speed / RADIUS)


func staggered() -> bool:
	return false


func holds(ball) -> bool:
	return ball.kit.hooked and ball.kit.anchor_body == self


# Low in front of it, where the next thing is to be rolled over.
func in_front(at: Vector3) -> bool:
	var off := at - global_position
	return off.dot(way) > UNDER_M and off.y < 0.0 and off.length() < RADIUS + UNDER_NEAR_M


# Once a tick, for whoever may be holding a line. Low in front it just lets go. Over the top it lets go, and they fly.
func step_line(ball) -> void:
	if not holds(ball):
		return
	if speed > 0.0 and in_front(ball.ball_position()):
		ball.release_grapple()
		return
	if not _lifts:
		return
	var velocity: Vector3 = ball.state.velocity
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if _fresh:
		_fresh = false
		_came = flat.length()
	if (skin.to_global(_spot) - global_position).y < RADIUS * LET_GO:
		return
	_lifts = false
	ball.release_grapple()
	flat = flat.limit_length(maxf(_came, speed * LIFT_ON))
	flat.y = maxf(velocity.y, LIFT_UP * clampf(speed / LIFT_FULL, 0.5, 1.0))
	let_go.emit(flat)


func _bite(point: Vector3) -> void:
	var off := point - global_position
	var here := skin.to_local(point)
	_lifts = absf(here.x) < RADIUS * TREAD and off.dot(way) < 0.0 and speed > LIFT_FROM and off.y < RADIUS * LET_GO
	_spot = here.normalized() * RADIUS if _lifts else HOLE * (1.0 if here.x >= 0.0 else -1.0)
	_fresh = _lifts
