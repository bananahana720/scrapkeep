extends Node3D

# The mine's own machines, thrown into one line: each passes the ball to the next.
# A machine acts on the touch and never before it. Where the ball came from and which way the
# face stands decide the throw; the machine bends it part of the way toward what comes next.
# The ball always leaves faster than it came, and nothing holds it, the keys or the camera.

const Tuning := preload("res://src/movement/tuning.gd")

const SKIN := 0.06
const BEND_SHARE := 0.45
const BEND_MAX := deg_to_rad(24.0)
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
# How much of its bend a machine gives, 0 to 1. Only a test turns it down.
var help := 1.0

var _chain_left := 0.0


func setup(rows: Array, ground: Callable, g: float) -> void:
	gravity = g
	for row in rows:
		var at := Vector2(float(row["at"][0]), float(row["at"][1]))
		machines.append({"row": row, "at": at, "base": float(ground.call(at.x, at.y)), "rest": 0.0})


func reset() -> void:
	chain = 0
	_chain_left = 0.0
	for m in machines:
		m["rest"] = 0.0


# One tick, before the solver moves the ball. Returns the throw, or nothing.
func step(delta: float, ball: Vector3, velocity: Vector3) -> Dictionary:
	_chain_left = maxf(0.0, _chain_left - delta)
	if _chain_left <= 0.0:
		chain = 0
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
	var out := throw_velocity(velocity, best["normal"], met, level, _aims(m), float(m["row"].get("arc", 0.5)), gravity, help)
	chain += 1
	_chain_left = CHAIN_S
	return out.merged({"id": m["row"]["id"], "kind": m["row"]["kind"], "level": level, "chain": chain, "at": ball, "normal": best["normal"]})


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


# Where a ball's middle is when it meets the machine's front square on. A deep machine aimed at by its own
# middle would be met near a corner.
static func _strike_point(m: Dictionary) -> Vector3:
	var row: Dictionary = m["row"]
	var heading := deg_to_rad(float(row["face_deg"]))
	var out := float(row["size"][2]) * 0.5 + Tuning.RADIUS
	return Vector3(m["at"].x + sin(heading) * out, float(m["base"]) + Tuning.RADIUS, m["at"].y + cos(heading) * out)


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


# `free` is the heading the ball would take off a plain wall, `bend` what the machine adds to it.
static func throw_velocity(velocity: Vector3, normal: Vector3, ball: Vector3, level: int, aims: Array[Vector3], arc: float, g: float, share := 1.0) -> Dictionary:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var free := flat.bounce(normal).normalized() if flat.length() > 0.5 else normal
	var speed := maxf(velocity.length() + gain(velocity.length()), FLOOR_SPEEDS[level])
	var bend := 0.0
	var off := 0.0
	var aim := Vector3.INF
	for at in aims:
		var to := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
		var turn := free.signed_angle_to(to, Vector3.UP)
		if absf(turn) <= AIM_REACH and (aim == Vector3.INF or absf(turn) < absf(off)):
			aim = at
			off = turn
	if aim != Vector3.INF:
		bend = clampf(off * BEND_SHARE, -BEND_MAX, BEND_MAX) * share
	var heading := free.rotated(Vector3.UP, bend)
	var lift := LIFT_MIN
	if aim != Vector3.INF:
		var far := Vector2(aim.x - ball.x, aim.z - ball.z).length()
		lift = clampf(arc * g * 0.5 * far / speed, LIFT_MIN, LIFT_MAX)
	return {"velocity": heading * speed + Vector3.UP * lift, "free": free, "bend": bend, "off": off, "aim": aim}
