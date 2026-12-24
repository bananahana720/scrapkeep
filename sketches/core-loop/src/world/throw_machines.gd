extends Node3D

# The mine's own machines, thrown into one line: each passes the ball to the next.
# A machine acts on the touch and never before it. Where the ball came from and which way the
# face stands decide the throw; early in a line the machine bends it part of the way toward what comes next.
# A boost pressed in the moment of the touch throws the ball farther and along the player's own aim.
# The ball always leaves faster than it came, and nothing holds it, the keys or the camera.

const Tuning := preload("res://src/movement/tuning.gd")

const SKIN := 0.06
const BEND_SHARE := 0.45
const BEND_MAX := deg_to_rad(24.0)
# How much of that bend the first, second, third and every later hit of a line gets. The first ball in comes from
# anywhere, so it gets the most; the end is the player's.
const HELP := [1.3, 1.0, 0.5, 0.0]
# The same for the aim of a timed hit: keys alone point only every 45 degrees, so the first machine helps there too.
const AIM_HELP := [1.0, 0.0, 0.0, 0.0]
const EARLY_S := 0.15
const LATE_S := 0.1
# A press sooner than this after the last one is mashing, and mashing is no timing.
const MASH_S := 0.4
const TIMED_GAIN := 8.0
const TIMED_GAIN_FAST := 2.0
# A machine cannot throw the ball into itself: an aim behind its face goes along it, this far off.
const OFF_FACE := deg_to_rad(10.0)
const AIM_REACH := deg_to_rad(60.0)
const FLOOR_SPEEDS := [24.0, 28.0, 32.0, 36.0]
const GAIN := 4.0
const GAIN_FAST := 1.5
const FAST_FROM := 30.0
const FAST_TO := 45.0
const LIFT_MIN := 3.0
const LIFT_MAX := 19.0
const REST_S := 0.3
const CHAIN_S := 5.0
const SWEEP_STEPS := 12

var gravity := 26.0
var machines: Array[Dictionary] = []
var chain := 0
# How much of its bend a machine gives, 0 to 1, and whether a line keeps all of it. Only a test changes these.
var help := 1.0
var full_help := false

var _chain_left := 0.0
var _pressed_ago := INF
var _press_counts := false
var _late := {}


func setup(rows: Array, ground: Callable, g: float) -> void:
	gravity = g
	for row in rows:
		var at := Vector2(float(row["at"][0]), float(row["at"][1]))
		machines.append({"row": row, "at": at, "base": float(ground.call(at.x, at.y)), "rest": 0.0})


func reset() -> void:
	chain = 0
	_chain_left = 0.0
	_pressed_ago = INF
	_press_counts = false
	_late = {}
	for m in machines:
		m["rest"] = 0.0


# One tick, before the solver moves the ball. `aim` is where the player points, `pressed` the tick the boost key
# goes down. Returns the throw, or nothing. A throw with `late` in it is the same hit again, now timed.
func step(delta: float, ball: Vector3, velocity: Vector3, aim := Vector3.ZERO, pressed := false) -> Dictionary:
	_chain_left = maxf(0.0, _chain_left - delta)
	if _chain_left <= 0.0:
		chain = 0
	_pressed_ago += delta
	if pressed:
		_press_counts = _pressed_ago > MASH_S
		_pressed_ago = 0.0
	if not _late.is_empty():
		_late["left"] -= delta
		if _late["left"] < -0.0001:
			_late = {}
		elif pressed and _press_counts:
			_press_counts = false
			var again: Dictionary = _late["hit"].duplicate()
			var from: Dictionary = _late["machine"]
			_late = {}
			again.merge(timed_velocity(velocity, again["normal"], _helped(aim, ball, again["level"], from), again["velocity"].y), true)
			again["late"] = true
			again["at"] = ball
			return again
	var best := {}
	for m in machines:
		m["rest"] = maxf(0.0, float(m["rest"]) - delta)
		if m["rest"] > 0.0:
			continue
		var hit := touch(m, ball, velocity, delta)
		# Two in one tick: the earlier touch wins, then the row order.
		if not hit.is_empty() and (best.is_empty() or hit["t"] < best["t"]):
			best = hit
			best["machine"] = m
	if best.is_empty():
		return {}
	var m: Dictionary = best["machine"]
	m["rest"] = REST_S
	var level := mini(chain, FLOOR_SPEEDS.size() - 1)
	# Aimed from the point of the touch, not from where this tick happens to find the ball.
	var met: Vector3 = ball + velocity * float(best["t"])
	var out := throw_velocity(velocity, best["normal"], met, level, _aims(m), float(m["row"].get("arc", 0.5)), gravity, help * (1.0 if full_help else HELP[level]))
	out["timed"] = _press_counts and _pressed_ago + float(best["t"]) <= EARLY_S + 0.0001
	if out["timed"]:
		_press_counts = false
		out.merge(timed_velocity(velocity, best["normal"], _helped(aim, met, level, m), out["velocity"].y, Vector2(out["velocity"].x, out["velocity"].z).length()), true)
	chain += 1
	_chain_left = CHAIN_S
	out.merge({"id": m["row"]["id"], "kind": m["row"]["kind"], "level": level, "chain": chain, "at": ball, "normal": best["normal"]})
	_late = {} if out["timed"] else {"left": LATE_S, "hit": out, "machine": m}
	return out


func _helped(aim: Vector3, ball: Vector3, level: int, m: Dictionary) -> Vector3:
	var flat := Vector3(aim.x, 0.0, aim.z)
	if AIM_HELP[level] <= 0.0 or flat.length() < 0.01:
		return aim
	return flat.rotated(Vector3.UP, _nearest(flat, ball, _aims(m))["bend"] * AIM_HELP[level] * help)


# Of all aims the one this heading has to turn least for: where it is, how far off, and the turn a machine gives.
static func _nearest(heading: Vector3, ball: Vector3, aims: Array[Vector3]) -> Dictionary:
	var out := {"aim": Vector3.INF, "off": 0.0, "bend": 0.0}
	for at in aims:
		var turn := heading.signed_angle_to(Vector3(at.x - ball.x, 0.0, at.z - ball.z), Vector3.UP)
		if absf(turn) <= AIM_REACH and (out["aim"] == Vector3.INF or absf(turn) < absf(out["off"])):
			out = {"aim": at, "off": turn, "bend": clampf(turn * BEND_SHARE, -BEND_MAX, BEND_MAX)}
	return out


# Where a machine would like the ball to go: the row's own order, first choice first.
func _aims(m: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for aim in m["row"].get("next", []):
		if aim is Array:
			out.append(Vector3(float(aim[0]), float(m["base"]) + Tuning.RADIUS, float(aim[1])))
			continue
		for other in machines:
			if other["row"]["id"] == aim:
				out.append(_strike_point(other))
	return out


func strike_point(index: int) -> Vector3:
	return _strike_point(machines[index])


# Where a ball's middle is when it meets the machine's front square on, at its mouth if it has one. A deep machine aimed at by its own
# middle would be met near a corner.
static func _strike_point(m: Dictionary) -> Vector3:
	var row: Dictionary = m["row"]
	var heading := deg_to_rad(float(row["face_deg"]))
	var out := float(row["size"][2]) * 0.5 + Tuning.RADIUS
	var along := float(row.get("mouth", {"off": 0.0})["off"])
	return Vector3(m["at"].x + sin(heading) * out + cos(heading) * along, float(m["base"]) + Tuning.RADIUS,
		m["at"].y + cos(heading) * out - sin(heading) * along)


# The first moment within this tick at which the ball meets the machine, and the face it meets.
static func touch(m: Dictionary, ball: Vector3, velocity: Vector3, delta: float) -> Dictionary:
	var row: Dictionary = m["row"]
	var size: Array = row["size"]
	if ball.y - Tuning.RADIUS > float(m["base"]) + float(size[1]) or ball.y < float(m["base"]) - Tuning.RADIUS:
		return {}
	var from := Vector2(ball.x, ball.z)
	var move := Vector2(velocity.x, velocity.z)
	var speed := move.length()
	if speed < 0.01:
		return {}
	var t := 0.0
	for i in SWEEP_STEPS:
		var face := _face(row, m["at"], from + move * t)
		var gap := float(face["gap"]) - Tuning.RADIUS - SKIN
		if gap <= 0.001:
			var n: Vector2 = face["normal"]
			return {"t": t, "normal": Vector3(n.x, 0.0, n.y)} if move.dot(n) < 0.0 else {}
		t += gap / speed
		if t > delta:
			return {}
	return {}


static func _face(row: Dictionary, at: Vector2, point: Vector2) -> Dictionary:
	var size: Array = row["size"]
	var rel := point - at
	var heading := deg_to_rad(float(row["face_deg"]))
	var out := Vector2(sin(heading), cos(heading))
	var side := Vector2(out.y, -out.x)
	var local := Vector2(rel.dot(side), rel.dot(out))
	var half := Vector2(float(size[0]), float(size[2])) * 0.5
	var over := local.abs() - half
	var n: Vector2
	var gap: float
	if over.x > 0.0 and over.y > 0.0:
		gap = over.length()
		n = over / gap
	elif over.y > over.x:
		gap = over.y
		n = Vector2(0.0, 1.0)
	else:
		gap = over.x
		n = Vector2(1.0, 0.0)
	n *= Vector2(-1.0 if local.x < 0.0 else 1.0, -1.0 if local.y < 0.0 else 1.0)
	return {"gap": gap, "normal": side * n.x + out * n.y}


static func gain(speed: float) -> float:
	return lerpf(GAIN, GAIN_FAST, clampf(inverse_lerp(FAST_FROM, FAST_TO, speed), 0.0, 1.0))


# The player's own line, faster than the throw it replaces. `least` is the speed that throw would have had.
static func timed_velocity(velocity: Vector3, normal: Vector3, aim: Vector3, lift: float, least := 0.0) -> Dictionary:
	var flat := Vector3(aim.x, 0.0, aim.z)
	var heading := flat.normalized() if flat.length() > 0.01 else normal
	if heading.dot(normal) < sin(OFF_FACE):
		var along := heading - normal * heading.dot(normal)
		heading = (along.normalized() * cos(OFF_FACE) + normal * sin(OFF_FACE)) if along.length() > 0.01 else normal
	var speed := maxf(velocity.length(), least)
	speed += lerpf(TIMED_GAIN, TIMED_GAIN_FAST, clampf(inverse_lerp(FAST_FROM, FAST_TO, speed), 0.0, 1.0))
	return {"velocity": heading * speed + Vector3.UP * lift, "bend": 0.0, "timed": true}


# `free` is the heading the ball would take off a plain wall, `bend` what the machine adds to it.
static func throw_velocity(velocity: Vector3, normal: Vector3, ball: Vector3, level: int, aims: Array[Vector3], arc: float, g: float, share := 1.0) -> Dictionary:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var free := flat.bounce(normal).normalized() if flat.length() > 0.5 else normal
	var speed := maxf(velocity.length() + gain(velocity.length()), FLOOR_SPEEDS[level])
	var to := _nearest(free, ball, aims)
	var aim: Vector3 = to["aim"]
	var bend: float = to["bend"] * share
	var heading := free.rotated(Vector3.UP, bend)
	var lift := LIFT_MIN
	if aim != Vector3.INF:
		var far := Vector2(aim.x - ball.x, aim.z - ball.z).length()
		lift = clampf(arc * g * 0.5 * far / speed, LIFT_MIN, LIFT_MAX)
	return {"velocity": heading * speed + Vector3.UP * lift, "free": free, "bend": bend, "off": to["off"], "aim": aim}
