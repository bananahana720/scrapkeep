extends RefCounted
# Stand-ins that play a line of throwing machines through the keys alone:
#   none     no key at all
#   forward  holds W and never turns
#   steer    turns toward the next machine 0.2 s after each hit
#   timed    steers, and boosts around each touch, 0.12 s early to 0.08 s late, aiming up to 4 degrees off
#   mash     steers, and hammers the boost key all the way

const Machines := preload("res://src/world/throw_machines.gd")

const REACT_S := 0.2
const LEADS := [0.12, 0.05, 0.0, -0.05, -0.08]
const AIM_OFF := [-4.0, 2.0, 0.0, 3.0, -2.0]
const MASH_EVERY_S := 0.25
const AFTER_LAST := Vector3(0.0, 0.0, 255.0)

var _who: String
var _source
var _machines: Machines
var _n: int
var _pressed_for := -1
var _mash_in := 0.0


# `n` picks where in its list of leads and aims this one starts.
func _init(who: String, source, machines: Machines, n: int) -> void:
	_who = who
	_source = source
	_machines = machines
	_n = n
	_source.hold = {"move": Vector2(0.0, 1.0)} if who != "none" else {}


# Once a tick: `hits` so far, and the seconds since the last of them.
func play(tick: float, at: Vector3, v: Vector3, basis: Basis, hits: int, quiet: float) -> void:
	if _who in ["none", "forward"]:
		return
	var last_row := _machines.machines.size()
	var k := mini(hits, last_row)
	var since := quiet if hits > 0 else INF
	var way := _toward(at, v, _spot(k)) if since > REACT_S else Vector3.ZERO
	if _who == "timed":
		# Around the touch the keys point where the ball shall go next.
		var lead: float = LEADS[(_n + k) % LEADS.size()]
		var last: float = LEADS[(_n + k - 1) % LEADS.size()] if k > 0 else 0.0
		if k > 0 and since < 0.12 and last <= 0.0 and _pressed_for < k:
			way = _aimed(at, _spot(k), _n + k)
			# A key set now is read on the next tick.
			if since + tick * 1.5 >= -last:
				_source.press = {"shift_pressed": true}
				_pressed_for = k
		elif k < last_row and _due(k, at, v, maxf(lead, 0.0) + 0.1):
			way = _aimed(at, _spot(k + 1), _n + k + 1)
			if lead > 0.0 and _pressed_for < k + 1 and _due(k, at, v, lead):
				_source.press = {"shift_pressed": true}
				_pressed_for = k + 1
	elif _who == "mash":
		_mash_in -= tick
		if _mash_in <= 0.0:
			_mash_in += MASH_EVERY_S
			_source.press = {"shift_pressed": true}
	if way != Vector3.ZERO:
		var local: Vector3 = basis.inverse() * way
		_source.hold = {"move": Vector2(local.x, -local.z).normalized()}


func _spot(k: int) -> Vector3:
	return _machines.strike_point(k) if k < _machines.machines.size() else AFTER_LAST


func _due(k: int, at: Vector3, v: Vector3, seconds: float) -> bool:
	return not Machines.touch(_machines.machines[k], at, v, seconds).is_empty()


func _aimed(at: Vector3, to: Vector3, n: int) -> Vector3:
	return Vector3(to.x - at.x, 0.0, to.z - at.z).normalized().rotated(Vector3.UP, deg_to_rad(AIM_OFF[n % AIM_OFF.size()]))


# Pushes against the drift, as a player does: across the line while it is off, along it once it is on.
static func _toward(at: Vector3, v: Vector3, to: Vector3) -> Vector3:
	var want := Vector3(to.x - at.x, 0.0, to.z - at.z).normalized()
	var flat := Vector3(v.x, 0.0, v.z).normalized()
	var off := flat.signed_angle_to(want, Vector3.UP)
	if absf(off) < deg_to_rad(1.5) or absf(off) > PI * 0.6:
		return want
	return (want * 0.3 + flat.rotated(Vector3.UP, signf(off) * PI * 0.5)).normalized()
