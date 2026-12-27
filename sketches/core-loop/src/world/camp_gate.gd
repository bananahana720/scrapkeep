extends Node3D

# The launch gate at work. Pressure climbs in its gauges as a ball comes near, steam leaks from the
# cylinders and the lamps swing in its wind. A ball that rolls into the cradle is thrown: the arms close
# over it and the run starts. Whoever rolls out into the country past the gate starts it too, unthrown.

const Recipes := preload("res://src/world/park/park_recipes.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")

# Slower than this a ball stands.
const STANDS_MPS := 0.6
# North of this, in Camp's metres, over the last bank, a ball on its way out has left.
const GONE_Z := -116.0
# From here on it has left even if its player would sooner turn round, as long as it rolls north and not across.
const FAR_GONE_Z := -150.0
# The canyon's mouth there, west to east. Beside it lies the rock, and whoever got up over the rim out there has only
# gone out north if they roll and steer that way.
const MOUTH_X := [-33.0, 168.0]
const NORTHWARD := 0.7
# Whoever steers at least this much onward, as a share of all they steer, does not want to turn round.
const ONWARD := 0.3
# In the gate's own metres, its mouth towards +Z.
const CRADLE_X := 2.3
const CRADLE_Z := [-3.4, 2.9]
const HEARS_M := 34.0
const OPEN_DEG := 44.0
const CLOSE_S := 0.16
const LEAK_EVERY_S := [2.6, 0.35]
# A lamp on its bracket: how fast it swings back and forth and comes to rest, how far off it feels a ball
# go by, how hard, and how far it can swing.
const SWING_RATE := 3.4
const SWING_REST := 0.32
const SWING_HEARS_M := 15.0
const SWING_PUSH := 0.0085
# This many m/s are added to every ball, so that a slow one moves them too.
const SWING_EASY := 20.0
const SWING_MOST := 0.85

# Steam came out there, in Camp's metres.
signal leaked(at: Vector3, many: int)

var pressure := 0.0
var closed := 0.0
var fired := false

var _yard
var _frame := Transform3D.IDENTITY
var _arms: Array[Node3D] = []
var _solids: Array[StaticBody3D] = []
var _needles: Array[Node3D] = []
var _lamps: Array[Node3D] = []
# Of each lamp: how far it hangs aside, across and along the gate, and how fast that changes.
var _aside: Array[Vector2] = []
var _swing: Array[Vector2] = []
var _leak := 0.0
var _clock := 0.0
var _side := 0


func setup(yard) -> void:
	name = "CampGate"
	_yard = yard
	_frame = yard.places["gate"].transform
	_arms = yard.arms
	_needles = yard.needles
	_lamps = yard.gate_lamps
	for lamp in _lamps:
		_aside.append(Vector2.ZERO)
		_swing.append(Vector2.ZERO)
	for arm in _arms:
		_solids.append(arm.get_node("Collider"))
	open()


func open() -> void:
	fired = false
	closed = 0.0
	for solid in _solids:
		solid.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	_pose()


# Whether whoever steers so, with -Z as the way out, would go on. A player with a stick at rest lets the ball roll.
# `steered` is what the player holds, not where the ground under the ball turns it.
static func _onward(steered: Vector3) -> bool:
	return BallRules.at_rest(Vector2(steered.x, steered.z)) or _steers_out(steered)


static func _steers_out(steered: Vector3) -> bool:
	return not BallRules.at_rest(Vector2(steered.x, steered.z)) and -steered.normalized().z > ONWARD


# Whether a ball there, moving so and steered so, is a ball that wants to leave. One that only slides in while
# its player pulls it back stays.
static func takes(at: Vector3, velocity: Vector3, steered := Vector3.ZERO) -> bool:
	return absf(at.x) < CRADLE_X and at.z > CRADLE_Z[0] and at.z < CRADLE_Z[1] and at.y < 3.0 and velocity.z < -STANDS_MPS and _onward(steered)


# Whether a ball there, moving so, both in Camp's metres, is on its way out into the country. `steered` is the way
# its player steers it, ZERO if they let it roll: a ball that only slides on while they turn it round stays. Beside the
# mouth one that they let roll stays too.
static func leaves(at: Vector3, velocity: Vector3, steered := Vector3.ZERO) -> bool:
	if at.z > GONE_Z or velocity.z > -STANDS_MPS:
		return false
	var north := -Vector2(velocity.x, velocity.z).normalized().y > NORTHWARD
	if at.x < MOUTH_X[0] or at.x > MOUTH_X[1]:
		return north and _steers_out(steered)
	return _onward(steered) or north and at.z < FAR_GONE_Z


# `at`, `velocity` and the way it is `steered` are the ball's in Camp's metres. True in the one step that takes
# the ball, which only happens while the gate is `ready` for one.
func step(delta: float, at: Vector3, velocity: Vector3, ready: bool, motion: bool, steered := Vector3.ZERO) -> bool:
	_clock += delta
	var here := _frame.affine_inverse() * at
	var going := _frame.basis.inverse() * velocity
	var near := 1.0 - clampf(Vector2(here.x, here.z).length() / HEARS_M, 0.0, 1.0)
	var want := 1.0 if fired else 0.12 + 0.62 * smoothstep(0.0, 1.0, near) + 0.2 * near * clampf(-going.z / 20.0, 0.0, 1.0)
	pressure = move_toward(pressure, want, delta * (5.0 if fired else 0.9))
	if fired:
		closed = move_toward(closed, 1.0, delta / CLOSE_S)
	_pose(motion)
	_swing_lamps(delta, here, going, motion)
	_leak -= delta
	if _leak <= 0.0 and near > 0.05:
		_leak = lerpf(LEAK_EVERY_S[0], LEAK_EVERY_S[1], pressure)
		_side = (_side + 1) % 2
		leaked.emit(_yard.point("gate", ["steam_a", "steam_b"][_side]), 2 + int(pressure * 3.0))
	if fired or not ready or not takes(here, going, _frame.basis.inverse() * steered):
		return false
	fire()
	return true


func fire() -> void:
	fired = true
	# The arms meet right behind a thrown ball, where its lens still has to pass.
	for solid in _solids:
		solid.set_collision_layer_value(Recipes.WORLD_LAYER, false)
	for socket: String in ["steam_a", "steam_b", "steam_c"]:
		leaked.emit(_yard.point("gate", socket), 12)


# The wind of a ball going by takes the lamps along, a fast one further. Afterwards they swing out.
func _swing_lamps(delta: float, here: Vector3, going: Vector3, motion: bool) -> void:
	for k in _lamps.size():
		if not motion:
			_aside[k] = Vector2.ZERO
			_swing[k] = Vector2.ZERO
		else:
			var hangs := _lamps[k].position
			var near := 1.0 - clampf(Vector2(here.x - hangs.x, here.z - hangs.z).length() / SWING_HEARS_M, 0.0, 1.0)
			var flow := Vector2(going.x, going.z)
			var push := flow * (flow.length() + SWING_EASY) * near * SWING_PUSH
			# Never quite still: there is always a little wind.
			push += Vector2(sin(_clock * 1.9 + k * 2.0), sin(_clock * 2.7 + k)) * 0.09
			_swing[k] += (push - _aside[k] * SWING_RATE * SWING_RATE - _swing[k] * 2.0 * SWING_REST) * delta
			_aside[k] = (_aside[k] + _swing[k] * delta).limit_length(SWING_MOST)
		_lamps[k].basis = Basis.from_euler(Vector3(-_aside[k].y, 0.0, _aside[k].x))


# How far the lamp that swings most hangs aside, in radians.
func sway() -> float:
	var most := 0.0
	for aside in _aside:
		most = maxf(most, aside.length())
	return most


func _pose(motion := true) -> void:
	for k in _arms.size():
		var side := -1.0 if k == 0 else 1.0
		var ease := closed * closed * (3.0 - 2.0 * closed)
		_arms[k].basis = Basis(Vector3.BACK, -side * deg_to_rad(lerpf(OPEN_DEG, 5.0, ease)))
	for k in _needles.size():
		var shake := 0.03 * sin(_clock * (31.0 + 7.0 * k)) * pressure if motion else 0.0
		_needles[k].rotation.z = deg_to_rad(225.0 - 270.0 * clampf(pressure * (1.0 - 0.13 * k) + shake, 0.0, 1.0))
