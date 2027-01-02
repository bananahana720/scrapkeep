extends RefCounted

# Hang in the air, then fall on a machine. The hanging ball flies on and bends to where the player looks.
# Off unless the dial "stoop" is on. The player starts it, holds it and leaves it at any time.
# No dive ends slower than the ball came in.

const OWN_BUTTON := 1

const HANG_S := 1.6
# Who commits this soon gets the whole hang back from a hit. Who waits longer gets only a little.
const QUICK_S := 0.9
const SLOW_BACK_S := 0.5
# A dive that hits nothing leaves the ball down among them for this long.
const MISS_S := 1.5
const HANG_M := 11.0
const RISE_MPS := 14.0
const SINK_MPS := 6.0
const LIFT_MPS := 13.0
const HOLD_S := 0.2
const TURN := deg_to_rad(100.0)
const DIVE_MPS := 37.5
const DIVE_MORE := 1.25
const DIVE_S := 1.2
const DIVE_DOWN := 0.35
const LOCK_M := 44.0
const LOCK_COS := 0.94
const TOUCH_M := 2.8
const SPLASH_M := 4.5
# What a dive may add on its own. A ball that came in faster leaves as fast as it came.
const GAIN_MPS := 30.0
const HOP_HIT := 12.0
const HOP_MISS := 5.0
# Steeper than this, a dive has no direction of its own along the ground and keeps the one the ball came with.
const STEEP := 0.2
# The air takes less than this share of the speed in a step. What takes more is a wall.
const AIR_SHARE := 0.03
const STOPPED := 0.5

var on := false
var own_button := false
var hanging := false
var diving := false
var left := HANG_S
var brought := 0.0
var wants_dive := false
var target: Node3D
# Whether the ball touched a machine on the way down, and which. One that the touch itself beat may be gone already.
var touched := false
var struck: Node3D
var way := Vector3.ZERO
var speed := 0.0
var hits := 0
var misses := 0

var _eye := Vector3.ZERO
var _look := Vector3.FORWARD
var _held := 0.0
var _age := 0.0
var _hung := 0.0
var _down := 0.0
var _flew := 0.0
var _blocked := false
var _heading := Vector3.ZERO


func reset() -> void:
	hanging = false
	diving = false
	wants_dive = false
	target = null
	touched = false
	struck = null
	left = HANG_S
	_held = 0.0
	_down = 0.0


# Where the crosshair stands, as it is for the hook.
func see(eye: Vector3, look: Vector3) -> void:
	_eye = eye
	_look = look


# The machine nearest to the crosshair below the ball, or null.
func mark(ball: Vector3, machines: Array) -> Node3D:
	var best: Node3D = null
	var best_cos := LOCK_COS
	for machine: Node3D in machines:
		var to := machine.global_position - _eye
		if machine.global_position.y > ball.y or to.length() > LOCK_M or (machine.has_method("is_dead") and machine.call("is_dead")):
			continue
		var along := to.normalized().dot(_look)
		if along > best_cos:
			best_cos = along
			best = machine
	return best


func touch(machine: Node3D) -> void:
	if diving:
		touched = true
		struck = machine


# "free" says that neither the hook nor a slam has the ball. Who pulls back slows down here as anywhere.
func step(held: bool, free: bool, pulls_back: bool, grounded: bool, gravity: float, look: Vector3, body_state: PhysicsDirectBodyState3D) -> void:
	var delta := body_state.step
	var v := body_state.linear_velocity
	if diving:
		_blocked = _blocked or (_age > 0.0 and v.dot(way) < speed * STOPPED)
		_age += delta
		body_state.linear_velocity = way * speed
		return
	_held = _held + delta if held else 0.0
	_down = maxf(0.0, _down - delta)
	if grounded and _down <= 0.0:
		left = HANG_S
	var high := height(body_state)
	var may: bool = held and left > 0.0 and _down <= 0.0 and free
	if may and not hanging and (own_button or (not grounded and _held >= HOLD_S)):
		hanging = true
		_age = 0.0
		brought = Vector2(v.x, v.z).length()
		_flew = brought
	elif not may:
		hanging = false
	if not hanging:
		wants_dive = false
		return
	_age += delta
	left -= delta
	if wants_dive:
		_dive(gravity, look, high, body_state)
		return
	var flat := Vector3(v.x, 0.0, v.z)
	var to := Vector3(look.x, 0.0, look.z)
	if flat.length() > 0.5 and to.length() > 0.01:
		flat = flat.rotated(Vector3.UP, clampf(flat.signed_angle_to(to, Vector3.UP), -TURN * delta, TURN * delta))
	if pulls_back:
		brought = flat.length()
	elif flat.length() > _flew * (1.0 - AIR_SHARE):
		flat = flat.normalized() * maxf(flat.length(), _flew)
	_flew = flat.length()
	v = flat
	v.y = clampf((HANG_M - high) * 3.0, -SINK_MPS, RISE_MPS)
	if grounded:
		v.y = LIFT_MPS
	body_state.linear_velocity = v


static func height(body_state: PhysicsDirectBodyState3D) -> float:
	var from := body_state.transform.origin
	var hit := body_state.get_space_state().intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, 1))
	var floor_at: Vector3 = hit.get("position", from + Vector3.DOWN * HANG_M)
	return from.y - floor_at.y


func _dive(gravity: float, look: Vector3, high: float, body_state: PhysicsDirectBodyState3D) -> void:
	wants_dive = false
	hanging = false
	diving = true
	touched = false
	struck = null
	_blocked = false
	_hung = _age
	_age = 0.0
	var v := body_state.linear_velocity
	_heading = Vector3(v.x, 0.0, v.z).normalized()
	var now := Vector2(v.x, v.z).length()
	brought = maxf(brought, now)
	speed = maxf(DIVE_MPS, DIVE_MORE * sqrt(now * now + 2.0 * gravity * maxf(0.0, high)))
	way = look
	# The crosshair was read a step ago, and the ball has flown on since.
	var eye := _eye + v * body_state.step
	var seen := body_state.get_space_state().intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + _look * LOCK_M * 2.0, 1))
	if not seen.is_empty():
		var spot: Vector3 = seen["position"]
		way = (spot - body_state.transform.origin).normalized()
	if is_instance_valid(target):
		var to := target.global_position - body_state.transform.origin
		var body := target as CharacterBody3D
		if body != null:
			to += body.velocity.slide(Vector3.UP) * to.length() / speed
		way = to.normalized()
	if way.y > -DIVE_DOWN:
		way = (Vector3(way.x, 0.0, way.z).normalized() * sqrt(1.0 - DIVE_DOWN * DIVE_DOWN) + Vector3.DOWN * DIVE_DOWN).normalized()
	body_state.linear_velocity = way * speed


func spent() -> bool:
	return diving and (_blocked or _age >= DIVE_S)


# How the ball leaves the blow: along the ground at no less than it brought, and up, higher off a machine.
func leaves(hit: bool) -> Vector3:
	var flat := Vector3(way.x, 0.0, way.z)
	var out := maxf(brought, minf(GAIN_MPS, flat.length() * speed * 0.9))
	diving = false
	if hit:
		left = HANG_S if _hung <= QUICK_S else minf(HANG_S, maxf(left, 0.0) + SLOW_BACK_S)
		hits += 1
	else:
		left = 0.0
		_down = MISS_S
		misses += 1
	return (flat.normalized() if flat.length() > STEEP else _heading) * out + Vector3.UP * (HOP_HIT if hit else HOP_MISS)
