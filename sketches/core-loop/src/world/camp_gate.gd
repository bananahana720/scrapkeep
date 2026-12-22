extends Node3D

# The launch gate at work. Pressure climbs in its gauges as a ball comes near, steam leaks from the
# cylinders, and a ball that rolls into the cradle at speed is thrown: the arms close over it and the run starts.

const Recipes := preload("res://src/world/park/park_recipes.gd")

const ROLL_IN_MPS := 6.0
# In the gate's own metres, its mouth towards +Z.
const CRADLE_X := 2.3
const CRADLE_Z := [-3.4, 2.9]
const HEARS_M := 34.0
const OPEN_DEG := 44.0
const CLOSE_S := 0.16
const LEAK_EVERY_S := [2.6, 0.35]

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
var _leak := 0.0
var _clock := 0.0
var _side := 0


func setup(yard) -> void:
	name = "CampGate"
	_yard = yard
	_frame = yard.places["gate"].transform
	_arms = yard.arms
	_needles = yard.needles
	for arm in _arms:
		_solids.append(arm.get_node("Collider"))
	open()


func open() -> void:
	fired = false
	closed = 0.0
	for solid in _solids:
		solid.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	_pose()


# Whether a ball there, moving so, is a ball that wants to leave.
static func takes(at: Vector3, velocity: Vector3) -> bool:
	return absf(at.x) < CRADLE_X and at.z > CRADLE_Z[0] and at.z < CRADLE_Z[1] and at.y < 3.0 and velocity.z < -ROLL_IN_MPS


# `at` and `velocity` are the ball's in Camp's metres. True in the one step that takes the ball,
# which only happens while the gate is `ready` for one.
func step(delta: float, at: Vector3, velocity: Vector3, ready: bool, motion: bool) -> bool:
	_clock += delta
	var here := _frame.affine_inverse() * at
	var going := _frame.basis.inverse() * velocity
	var near := 1.0 - clampf(Vector2(here.x, here.z).length() / HEARS_M, 0.0, 1.0)
	var want := 1.0 if fired else 0.12 + 0.62 * smoothstep(0.0, 1.0, near) + 0.2 * near * clampf(-going.z / 20.0, 0.0, 1.0)
	pressure = move_toward(pressure, want, delta * (5.0 if fired else 0.9))
	if fired:
		closed = move_toward(closed, 1.0, delta / CLOSE_S)
	_pose(motion)
	_leak -= delta
	if _leak <= 0.0 and near > 0.05:
		_leak = lerpf(LEAK_EVERY_S[0], LEAK_EVERY_S[1], pressure)
		_side = (_side + 1) % 2
		leaked.emit(_yard.point("gate", ["steam_a", "steam_b"][_side]), 2 + int(pressure * 3.0))
	if fired or not ready or not takes(here, going):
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


func _pose(motion := true) -> void:
	for k in _arms.size():
		var side := -1.0 if k == 0 else 1.0
		var ease := closed * closed * (3.0 - 2.0 * closed)
		_arms[k].basis = Basis(Vector3.BACK, -side * deg_to_rad(lerpf(OPEN_DEG, 5.0, ease)))
	for k in _needles.size():
		var shake := 0.03 * sin(_clock * (31.0 + 7.0 * k)) * pressure if motion else 0.0
		_needles[k].rotation.z = deg_to_rad(225.0 - 270.0 * clampf(pressure * (1.0 - 0.13 * k) + shake, 0.0, 1.0))
