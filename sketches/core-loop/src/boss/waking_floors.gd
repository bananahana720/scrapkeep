extends RefCounted

const Rules := preload("res://src/boss/boss_rules.gd")
const Posture := preload("res://src/combat/boss_posture.gd")

const ID_PREFIX := "waking_floor_"
const SPACING := 9.0
const ANTHEM_BPM_DELTA := [0, 10, 20, 20]


const THICKNESS := 0.8
const LEAVES := 6
const RING := 18.0
const ARC := TAU / LEAVES
# A ball rolling on the stick alone settles at 13.5 m/s and must be able to
# work a leaf. Opening the floor asks for more, or for a slam.
const RAM_SPEED := 12.0
const OPEN_SPEED := 14.0
const WARN := 1.0
const BROOM_RATE := 14.0 / RING
const BITE_INTERVAL := 6.0
const BACK_TIME := 1.8
const BEND := 1.18
const SEAT_RADIUS := 12.0
const STRIKE_ARC := 0.115
const REVERSE_TIME := 1.5
const TEARS := 5
const FIRST_PASS := 3
const THROWN := 5
const RAMP_WIDTH := 13.0
const RAMP_ARC := TAU * 5.0 / 6.0
const RAMP_HEIGHT := 10.0
const ENTRY := 21.5
const RAMP_STEPS := 48
# A jump, even a double one, stays part of the climb.
const RIDE_HEADROOM := 9.0
# Below this angle a ball does not fit under the planks, so the foot is solid.
# Its prow points up the lane and turns a ball aside before the roof closes.
const FOOT_ARC := 1.2
const PROW_ARC := 0.7
const PATCH_SECONDS := 12.0

enum { WHOLE, CRACK, TORN, PATCH, OPEN }

var leaves := [WHOLE, WHOLE, WHOLE, WHOLE, WHOLE, WHOLE]
var strikes := {}
var hump := Vector3.FORWARD * 22.0
var brood: Array[Vector3] = []
var repairs: Array[int] = []
var fitted := 0.0
var broom := 0.0
var swept := 0
var reversing := 0.0
var direction := 1.0
var ride_angle := 0.0
var ramp_line := Vector3.BACK
var riding := false
var opening := -1
var guided := false
var guide_leaf := -1
var idle := 0.0
var bite_left := 0.0
var debris := Vector3.ZERO
var debris_left := 0.0
var next_attack := 5.0
var age := 0.0
var ball_at := Vector3.ZERO
var bite_rise := 0.0
var repaired := 0
var back_at := Vector3.ZERO
var back_left := 0.0
var built_angle := 0.0
var last_struck := -1
var lockout := 0.0

var names: Array
var chunks: int
var shattered := 0
var ignored := 0


func _init(phase_names: Array = Rules.PHASE_NAMES, chunk_count: int = Posture.CHUNKS) -> void:
	names = phase_names.duplicate()
	chunks = chunk_count


func floor_count() -> int:
	return names.size()


func floor_id(k: int) -> String:
	return "%s%d" % [ID_PREFIX, k]


func floor_height(k: int) -> float:
	return float(floor_count() - k + 1) * SPACING


func live(k: int) -> bool:
	return k >= 1 and k <= floor_count() and k > shattered


func live_floors() -> Array[int]:
	var out: Array[int] = []
	for k in range(1, floor_count() + 1):
		if live(k):
			out.append(k)
	return out


func overlays() -> Array:
	var out := []
	for k in range(1, floor_count() + 1):
		out.append({"id": floor_id(k), "height": floor_height(k), "live": live(k)})
	return out


func overlay_height(id: String, ground: float) -> float:
	if not id.begins_with(ID_PREFIX):
		return -INF
	var tail := id.substr(ID_PREFIX.length())
	if not tail.is_valid_int():
		return -INF
	var k := tail.to_int()
	return ground + floor_height(k) if live(k) else -INF


func chunks_shattered(n: int) -> bool:
	if n < shattered:
		ignored += 1
		return false
	shattered = mini(n, chunks)
	return true


func on_posture(chunks_left: int) -> bool:
	return chunks_shattered(chunks - chunks_left)


func current_floor() -> int:
	var open := live_floors()
	return open[0] if not open.is_empty() else 0


func defeated() -> bool:
	return shattered >= chunks


func music_phase() -> int:
	return clampi(shattered + 1, 1, ANTHEM_BPM_DELTA.size())


func phase_name() -> String:
	var k := current_floor()
	if k > 0 and k <= names.size():
		return String(names[k - 1])
	return "Tidy"


func anthem_bpm_delta() -> int:
	return ANTHEM_BPM_DELTA[music_phase() - 1]


static func sector(at: Vector3) -> int:
	return posmod(roundi(atan2(at.x, at.z) / ARC), LEAVES)


static func spoke(i: int) -> Vector3:
	return Vector3(sin(i * ARC), 0.0, cos(i * ARC))


func descend(k: int) -> void:
	chunks_shattered(k)
	age = 0.0
	leaves.fill(WHOLE)
	strikes.clear()
	repairs.clear()
	brood.clear()
	fitted = 0.0
	bite_left = 0.0
	debris_left = 0.0
	next_attack = 5.0
	bite_rise = 0.0
	back_left = 0.0
	repaired = 0
	opening = -1
	last_struck = -1
	lockout = 0.0
	_progress()
	if k == 1:
		for i in 3:
			brood.append(Vector3(-3.0 * i, 0, -24))
	elif k == 2:
		for i in LEAVES:
			brood.append(spoke(i) * RING)


func _progress() -> void:
	idle = 0.0
	guided = false
	guide_leaf = -1


func target(i: int) -> Vector3:
	return strikes.get(i, spoke(i) * RING)


func ready(i: int) -> bool:
	match current_floor():
		1:
			return leaves[i] == CRACK and hump.distance_to(target(i)) <= 8.0
		2:
			return leaves[i] == TORN and repairs.size() >= TEARS
		3:
			return swept >= THROWN and leaves[i] == TORN
	return false


# A ram crosses a rivet. A slam can land anywhere on a leaf.
func strike(at: Vector3, slam: bool, speed: float) -> bool:
	if opening >= 0 or current_floor() == 0 or at.length() > 29.5 or at.length() < 2.0:
		return false
	var i := sector(at)
	var old: int = leaves[i]
	var ram := speed >= (8.0 if old == PATCH else RAM_SPEED) and at.distance_to(target(i)) < 4.0
	if not slam and (not ram or last_struck == i or lockout > 0.0):
		return false
	if ready(i) and (slam or (current_floor() != 1 and speed >= OPEN_SPEED)) and (current_floor() != 1 or hump.distance_to(at) <= 10.0):
		leaves[i] = OPEN
		opening = i
		ramp_line = spoke(i)
	elif old == WHOLE or old == PATCH:
		leaves[i] = TORN if old == PATCH else CRACK
		strikes[i] = at
	elif old == CRACK and current_floor() == 2:
		leaves[i] = TORN
	else:
		return false
	if leaves[i] == TORN:
		repairs.append(i)
	last_struck = i
	lockout = 0.6
	_progress()
	return true


# Advance mechanical work only. Time cannot open a leaf or finish the ride.
func tick(dt: float, ball: Vector3, travel := Vector3.ZERO) -> String:
	ball_at = ball
	bite_rise = maxf(0.0, bite_rise - dt)
	back_left = maxf(0.0, back_left - dt)
	age += dt
	idle += dt
	lockout -= dt
	if last_struck >= 0 and ball.distance_to(target(last_struck)) > 6.0:
		last_struck = -1
	if opening >= 0:
		return ""
	var cue := ""
	if idle + 0.00001 >= 20.0 and not guided and (current_floor() != 1 or age + dt < next_attack):
		guided = true
		cue = "guide"
	var k := current_floor()
	if k == 2 and not repairs.is_empty():
		fitted += dt
		for j in brood.size():
			var goal := target(repairs.front()) + Vector3.RIGHT * (j * 2.3)
			brood[j] = brood[j].move_toward(goal, dt * 8.0)
		if fitted + 0.00001 >= PATCH_SECONDS:
			leaves[repairs.pop_front()] = PATCH
			fitted = 0.0
			repaired += 1
			cue = "patch"
	if k == 3 and age >= 2.0:
		if reversing > 0.0:
			reversing = maxf(0.0, reversing - dt)
			return cue
		broom += dt * broom_rate()
		for i in LEAVES:
			if leaves[i] == CRACK and absf(angle_difference(broom, i * ARC)) < 0.055:
				leaves[i] = TORN
				brood[i] = Vector3.ZERO
				swept += 1
				_progress()
				cue = "sweep"
				if swept == FIRST_PASS:
					direction = -1.0
					reversing = REVERSE_TIME
					cue = "reverse"
	if k == 0 or k == 3:
		return cue
	if bite_left > 0.0:
		bite_left -= dt
		if bite_left < 0.00001:
			bite_left = 0.0
			bite_rise = 1.0
			return "bite"
		return cue
	if debris_left > 0.0:
		debris_left -= dt
		if debris_left < 0.00001:
			debris_left = 0.0
			return "fall"
		return cue
	# Lock the jaws a full second ahead. A steady cruise clears the
	# leading edge, while a player who stops on a bolt stays in reach.
	var aim := (ball + travel * 0.48).limit_length(26.0)
	if k == 1 and leaves.has(CRACK) and age < next_attack - 1.0:
		if leaves[sector(ball)] == CRACK:
			aim = target(sector(ball))
		elif guided:
			aim = target(leaves.find(CRACK))
	if bite_rise < 0.6:
		var pace := 13.0 if guided or age > next_attack - 1.0 else 4.4
		hump = hump.move_toward(aim, dt * pace)
	if k == 1 and age + 0.00001 >= next_attack:
		next_attack += BITE_INTERVAL
		bite_left = WARN
		return "rattle"
	# The second, fourth, ... job shakes a slab loose overhead.
	if k == 2 and repaired % 2 == 1 and not repairs.is_empty() and fitted < dt * 1.5:
		debris = (ball + travel * 0.48).limit_length(28.0)
		debris_left = WARN
		return "loose"
	return cue


func landed(at: Vector3) -> void:
	back_at = at
	back_left = BACK_TIME


func brush_hits(flat: Vector3, travel: Vector3, clearance: float) -> bool:
	if age < 3.0 or reversing > 0.0 or clearance >= 2.0:
		return false
	var along := Vector3(sin(broom), 0, cos(broom))
	var reach := clampf(flat.dot(along), 9.0, 27.0)
	return flat.distance_to(along * reach) < 1.65 and travel.dot(along.rotated(Vector3.UP, direction * PI * 0.5)) < 14.0


# A leaf the player should hit next. The drum follows the ball, so an arrow
# above the drum would only point at the player.
func _wanted(i: int) -> bool:
	match current_floor():
		1:
			return leaves[i] == CRACK or not leaves.has(CRACK)
		2:
			return (leaves[i] == TORN) == (repairs.size() >= TEARS)
		3:
			return leaves[i] == (TORN if swept >= THROWN else WHOLE)
	return false


# Keeps its leaf until that one is done, so the arrow never flits about.
func guide_at() -> Vector3:
	if guide_leaf < 0 or not _wanted(guide_leaf):
		guide_leaf = -1
		for i in LEAVES:
			if _wanted(i) and (guide_leaf < 0 or ball_at.distance_to(target(i)) < ball_at.distance_to(target(guide_leaf))):
				guide_leaf = i
	return target(guide_leaf) if guide_leaf >= 0 else work_at()


func work_at() -> Vector3:
	if current_floor() == 0:
		return ramp_line * ENTRY
	if current_floor() == 2 and not repairs.is_empty():
		return target(repairs.front())
	if current_floor() == 3:
		return Vector3.BACK.rotated(Vector3.UP, broom) * RING
	return hump


func broom_rate() -> float:
	return BROOM_RATE if direction > 0.0 else -BROOM_RATE * 1.3


# The far end bends away from the rim so the run-out faces the pit.
static func radius_at(angle: float) -> float:
	var turn := clampf((angle - RAMP_ARC + BEND) / BEND, 0.0, 1.0)
	return lerpf(ENTRY, SEAT_RADIUS, turn * turn)


func ramp_at(angle: float) -> Vector3:
	return ramp_line.rotated(Vector3.UP, angle) * radius_at(angle) + Vector3.UP * RAMP_HEIGHT * angle / RAMP_ARC


func ramp_angle(p: Vector3) -> float:
	return fposmod(atan2(p.x, p.z) - atan2(ramp_line.x, ramp_line.z), TAU)


func ramp_height(p: Vector3) -> float:
	var a := ramp_angle(p)
	if absf(Vector2(p.x, p.z).length() - radius_at(a)) > RAMP_WIDTH * 0.5 or a > RAMP_ARC:
		return 0.0
	return RAMP_HEIGHT * a / RAMP_ARC


# The press slides across the last plank so even a rider on the outer
# rail hits the bolt. Only the seat is fixed. The ride freezes at impact.
func bolt_at(t := 0.0) -> Vector3:
	var seat := ramp_at(RAMP_ARC)
	var line := smoothstep(RAMP_ARC - 0.82, RAMP_ARC - STRIKE_ARC, ride_angle) if riding else 0.0
	var across := lerpf(SEAT_RADIUS, ball_at.length(), line)
	var held := ramp_line.rotated(Vector3.UP, RAMP_ARC - line * STRIKE_ARC * 0.5) * across
	held.y = RAMP_HEIGHT + 1.8
	return held.lerp(seat, smoothstep(0.0, 0.24, t))


func ride(p: Vector3, grounded: bool) -> bool:
	var h := ramp_height(p)
	if h <= 0.0 or p.y < h - 0.2 or p.y > h + RIDE_HEADROOM:
		riding = false
	elif grounded and (h < 2.0 or ramp_angle(p) <= built_angle):
		riding = true
	if riding:
		ride_angle = ramp_angle(p)
		built_angle = maxf(built_angle, ride_angle)
	return riding and ride_angle > RAMP_ARC - STRIKE_ARC
