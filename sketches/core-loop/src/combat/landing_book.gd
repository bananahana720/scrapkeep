extends RefCounted

# When each ordinary enemy's hit will land on the ball, and the way out it leaves.
# Against a slow ball no two hits are booked closer than the stage's gap. Time is
# counted in physics ticks, scaled by the time scale, so every tick rate agrees.

# Stage 1 to 6: warning before a hit, least time between two hits, attackers at
# once, small machines that may attack at once while a Warden or boss is awake,
# the width of the arc the pack leaves open, and the share of the standard hull
# (core/damage_rule.gd) an ordinary hit costs (rolling or stopped).
const DamageRule := preload("res://src/core/damage_rule.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const STAGES := [
	{"warn": 1.5, "gap": 0.6, "attackers": 3, "in_fight": 3, "exit_deg": 90.0, "hit": 0.10},
	{"warn": 1.4, "gap": 0.55, "attackers": 3, "in_fight": 3, "exit_deg": 84.0, "hit": 0.12},
	{"warn": 1.3, "gap": 0.45, "attackers": 3, "in_fight": 3, "exit_deg": 78.0, "hit": 0.13},
	{"warn": 1.2, "gap": 0.45, "attackers": 3, "in_fight": 3, "exit_deg": 72.0, "hit": 0.14},
	{"warn": 1.1, "gap": 0.4, "attackers": 4, "in_fight": 3, "exit_deg": 66.0, "hit": 0.15},
	{"warn": 1.0, "gap": 0.35, "attackers": 4, "in_fight": 3, "exit_deg": 60.0, "hit": 0.16},
]
# How late a hit may run before its booking has to move.
const LATE_S := 0.05
const UNDER_ATTACK_S := 2.0
const SLOW_SPEED := 4.0
const SLOW_AFTER := 0.25
const STOPPED_AFTER := 1.0
# A shove from a hit must not read as driving away, so leaving takes more speed
# or distance than staying.
const GO_SPEED := 9.0
const GO_DIST := 8.0
# How near a body has to be to stand in the way out.
const EXIT_REACH := 12.0
# Right under the ball a unit stands in no one's way.
const UNDER_BALL := 2.0
const EXIT_STEPS := 24
const EXIT_TURN := deg_to_rad(35.0)
# While a mark shows the player a way out, nobody who only waits stands on it: so far ahead of the ball, and this much
# wider than ball and body.
const WAY_M := 10.0
const ROLLS_MPS := 3.0
const WAY_SPARE_M := 0.8
# One that means to get off the way and gets nowhere for PRESSED_S takes the first other way round its own body finds free
# for DETOUR_M, and keeps to it for DETOUR_S.
const PRESSED_S := 0.25
const PRESSED_SHARE := 0.25
const DETOUR_M := 3.0
const DETOUR_S := 0.9
const DETOURS := [PI * 0.5, -PI * 0.5, PI * 0.75, -PI * 0.75, PI]
# One attacker may have a main attack, a second blow and an elite trick booked.
const MAIN := 0
const FOLLOW_UP := 1
const ELITE := 2

static var _clock := 0.0
static var _seen_frame := -1
static var _entries := {}
static var _last_hit := -INF
static var _stage := 1
static var _slow_since := -INF
static var _slow := false
static var _stopped := false
static var _mounted := false
static var _anchor := Vector3.ZERO
static var _ball_at := Vector3.ZERO
static var _exit_yaw := INF
static var _loose := 0
static var _way := Vector3.ZERO
static var _roll := Vector3.ZERO
static var _promised := Vector3.ZERO
static var _promised_until := -INF
static var _detours := {}
static var _big_fight := false


static func _reset() -> void:
	_clock = 0.0
	_seen_frame = -1
	_entries = {}
	_last_hit = -INF
	_stage = 1
	_slow_since = -INF
	_slow = false
	_stopped = false
	_mounted = false
	_anchor = Vector3.ZERO
	_ball_at = Vector3.ZERO
	_exit_yaw = INF
	_loose = 0
	_way = Vector3.ZERO
	_roll = Vector3.ZERO
	_promised = Vector3.ZERO
	_promised_until = -INF
	_detours = {}
	_big_fight = false


static func now() -> float:
	var frame := Engine.get_physics_frames()
	if _seen_frame >= 0 and frame != _seen_frame:
		# Physics frames continue while the scene tree is paused.
		_clock += Engine.time_scale
	_seen_frame = frame
	return _clock


static func ticks(seconds: float) -> float:
	return ceilf(seconds * Engine.physics_ticks_per_second - 0.0001)


static func seconds(tick_count: float) -> float:
	return tick_count / Engine.physics_ticks_per_second


static func row() -> Dictionary:
	return STAGES[clampi(_stage, 1, STAGES.size()) - 1]


static func hit_share(stage: int) -> float:
	return STAGES[clampi(stage, 1, STAGES.size()) - 1].hit


## What a blow shows and sounds like on the ball of `run`: see DamageRule.hurt. Ask while the blow is being told.
static func hurt_of(run, blow: Dictionary) -> DamageRule.Hurt:
	return DamageRule.hurt(float(blow["hull"]), DamageRule.ordinary(hit_share(int(run.stage))), run.took_last_health())


static func slow() -> bool:
	return _slow


static func stopped() -> bool:
	return _stopped


static func mounted() -> bool:
	return _mounted


# Called once a physics tick with where the ball is and how fast it moves.
static func watch(at: Vector3, speed: float, mounted_now: bool, stage: int, big_fight := false) -> void:
	var t := now()
	_big_fight = big_fight
	_stage = stage
	_ball_at = at
	_mounted = mounted_now
	if mounted_now:
		if not _stopped:
			_anchor = at
		_slow = true
		_stopped = true
		_slow_since = minf(_slow_since if _slow_since > -INF else t, t)
		return
	if _stopped:
		if speed >= GO_SPEED or Vector2(at.x - _anchor.x, at.z - _anchor.z).length() >= GO_DIST:
			_stopped = false
			_slow = false
			_slow_since = -INF
			_exit_yaw = INF
		return
	if speed >= SLOW_SPEED:
		_slow = false
		_slow_since = -INF
		return
	if _slow_since == -INF:
		_slow_since = t
	_slow = t - _slow_since >= ticks(SLOW_AFTER)
	if t - _slow_since >= ticks(STOPPED_AFTER):
		_stopped = true
		_anchor = at


static func _key(unit: Object, slot: int) -> int:
	return unit.get_instance_id() * 4 + slot


static func entry_of(unit: Object, slot := MAIN) -> Dictionary:
	return _entries.get(_key(unit, slot), {})


# Books the earliest tick at least `lead` seconds off that no other hit is near,
# for an attack that will wait for it.
static func reserve(unit: Node3D, lead: float, slot := MAIN) -> void:
	_entries.erase(_key(unit, slot))
	_prune()
	var t := now()
	var at := t + ticks(lead)
	if _slow:
		var rules := row()
		var gap := ticks(rules.gap)
		# A second blow comes from an attack already on screen, often with the
		# ball held, so it keeps the gap without a fresh full warning.
		var notice: float = lead if slot == FOLLOW_UP else maxf(lead, rules.warn)
		at = maxf(t + ticks(notice), _last_hit + gap)
		var taken: Array = _entries.values().map(func(e: Dictionary) -> float: return e.tick)
		taken.sort()
		for other in taken:
			if at > other - gap and at < other + gap:
				at = other + gap
	_write(unit, slot, at, t)


# An attack that goes now and lands `lead` seconds on, whatever else is booked.
# Later reservations keep their distance from it.
static func claim(unit: Node3D, lead: float, slot := MAIN, big := false) -> void:
	var t := now()
	_write(unit, slot, t + ticks(lead), t, big)


static func _write(unit: Node3D, slot: int, at: float, booked: float, big := false) -> void:
	var key := _key(unit, slot)
	_entries[key] = {"id": key, "unit": unit, "by": unit.get_instance_id(), "tick": at, "booked": booked,
		"from": unit.global_position, "loose": false, "big": big}


static func due(unit: Object, lead: float, slot := MAIN) -> bool:
	var entry := entry_of(unit, slot)
	return not entry.is_empty() and now() >= float(entry.tick) - ticks(lead)


# Whether an attack this slow to arrive has missed the unit's booking already.
static func too_late(unit: Object, lead: float, slot := MAIN) -> bool:
	var entry := entry_of(unit, slot)
	return _slow and not entry.is_empty() and now() + ticks(lead) > float(entry.tick) + ticks(LATE_S)


# An attacker that starts later than its booking would land later. Its booking
# slides to the first moment from then that keeps the gap; it has been warned
# for already. True when it can go now.
static func keeps_gap(unit: Node3D, lead: float, slot := MAIN) -> bool:
	var entry := entry_of(unit, slot)
	var lands := now() + ticks(lead)
	if not _slow or lands <= float(entry.tick) + ticks(LATE_S):
		return true
	var gap := ticks(row().gap)
	var taken: Array = _entries.values().filter(func(e: Dictionary) -> bool: return e.id != entry.id).map(
		func(e: Dictionary) -> float: return e.tick)
	taken.sort()
	var at := maxf(lands, _last_hit + gap)
	for other in taken:
		if at > other - gap and at < other + gap:
			at = other + gap
	entry.tick = at
	return at <= lands


static func cancel(unit: Object, slot := MAIN) -> void:
	_entries.erase(_key(unit, slot))


# The attack has left the attacker (a shell in the air): it lands without them,
# and they are free to book the next one.
static func loose(unit: Object, slot := MAIN) -> void:
	var entry := entry_of(unit, slot)
	if entry.is_empty():
		return
	_entries.erase(entry.id)
	_loose += 1
	entry.id = -_loose
	entry.loose = true
	_entries[entry.id] = entry


static func landed() -> void:
	_last_hit = now()


# Whether the last hit is far enough back for another to land.
static func open() -> bool:
	return now() - _last_hit >= ticks(row().gap - LATE_S)


static func pending() -> int:
	_prune()
	var t := now()
	var count := 0
	for entry in _entries.values():
		if entry.tick > t:
			count += 1
	return count


# How many small machines may attack at once, or 0 while no Warden or boss is awake.
static func fight_cap() -> int:
	return int(row().in_fight) if _big_fight else 0


# The small machines whose hit is still to come, by instance id.
static func coming_from() -> Array:
	_prune()
	var t := now()
	return _entries.values().filter(func(e: Dictionary) -> bool: return e.tick > t and not e.big).map(
		func(e: Dictionary) -> int: return e.by)


# A hit is booked, or one landed a moment ago.
static func under_attack() -> bool:
	return pending() > 0 or now() - _last_hit < ticks(UNDER_ATTACK_S)


# Hits still to come on a slow ball, soonest first, each with the attacker's position and the
# seconds left. Two on one tick keep the order they were booked in.
static func incoming() -> Array:
	_prune()
	var t := now()
	var out: Array = []
	if not _slow:
		return out
	for entry in _entries.values():
		var left := float(entry.tick) - t
		if left < 0.0:
			continue
		var unit = entry.unit
		if is_instance_valid(unit) and (unit as Node3D).is_inside_tree():
			entry.from = (unit as Node3D).global_position
		var warn := maxf(float(entry.tick) - float(entry.booked), 1.0)
		out.append({"id": entry.id, "from": entry.from, "left": seconds(left), "warn": minf(seconds(warn), float(row().warn)), "booked": entry.booked})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.left < b.left if not is_equal_approx(a.left, b.left) else (a.booked < b.booked if a.booked != b.booked else a.id < b.id))
	return out


# The machine whose hit lands first, null while none is on its way.
static func next_striker() -> Node3D:
	var first: Node3D = null
	var soonest := INF
	for entry in _entries.values():
		var at := float(entry.tick)
		if at >= now() and at < soonest and is_instance_valid(entry.unit):
			soonest = at
			first = entry.unit
	return first


static func _prune() -> void:
	var cutoff := now() - ticks(row().gap)
	for id in _entries.keys():
		var entry: Dictionary = _entries[id]
		if entry.tick < cutoff or (not entry.loose and not is_instance_valid(entry.unit)):
			_entries.erase(id)


static func exit_open() -> bool:
	return _stopped and _exit_yaw != INF


# Whether the way out is the launch off a mount. A ball that hangs there does not roll out of a warning.
static func launch_leads() -> bool:
	return _mounted and exit_open()


static func exit_yaw() -> float:
	return _exit_yaw


# The level way through the gap the pack leaves round a ball that has stopped on the ground, ZERO while there is none.
static func open_side() -> Vector3:
	return Vector3(sin(_exit_yaw), 0.0, cos(_exit_yaw)) if exit_open() and not _mounted else Vector3.ZERO


static func exit_half() -> float:
	return deg_to_rad(float(row().exit_deg)) * 0.5


static func yaw_to(point: Vector3) -> float:
	return atan2(point.x - _ball_at.x, point.z - _ball_at.z)


static func ball_at() -> Vector3:
	return _ball_at


static func in_exit(point: Vector3) -> bool:
	if not exit_open():
		return false
	var flat := Vector2(point.x - _ball_at.x, point.z - _ball_at.z)
	return flat.length() > UNDER_BALL and flat.length() < EXIT_REACH and absf(angle_difference(_exit_yaw, yaw_to(point))) < exit_half()


# Which way a waiting body should drift: out of the way out at full speed,
# otherwise slowly round the ball and never back across the gap. A unit vector,
# scaled by how urgent it is.
static func around(point: Vector3, spin: float) -> Vector3:
	var flat := Vector3(point.x - _ball_at.x, 0.0, point.z - _ball_at.z)
	if flat.length() < 0.1:
		return Vector3.ZERO
	var radial := flat.normalized()
	var side := Vector3(radial.z, 0.0, -radial.x)
	if exit_open():
		var off := angle_difference(_exit_yaw, yaw_to(point))
		var clear := absf(off) - exit_half()
		if clear < 0.25:
			return side * (signf(off) if off != 0.0 else spin)
		if clear < 0.5 and spin * off < 0.0:
			return Vector3.ZERO
	return side * spin * 0.45


# The ball stands in a warning, and the player is shown this way out of it: the pack leaves that side open.
static func lead_out(way: Vector3, rolling := Vector3.ZERO) -> void:
	_way = way
	if way.is_zero_approx() and now() < _promised_until:
		_way = _promised
	_way = Vector3.ZERO if _mounted else Vector3(_way.x, 0.0, _way.z).normalized()
	_roll = Vector3(rolling.x, 0.0, rolling.z).normalized() if _way != Vector3.ZERO and rolling.length() > ROLLS_MPS else Vector3.ZERO
	if not _stopped or _mounted or way.is_zero_approx():
		return
	var yaw := atan2(way.x, way.z)
	if _exit_yaw == INF or absf(angle_difference(_exit_yaw, yaw)) > EXIT_TURN:
		_exit_yaw = yaw


# A blow was begun because the ball gets out of it by `way`: that way stays clear until it has landed.
static func promise(way: Vector3, seconds: float) -> void:
	_promised = way
	_promised_until = now() + ticks(seconds)


# How a waiting `body` (radius `wide`) that wants to go `desired` goes on so that the player's way out stays open. One on it
# leaves it at `pace`, one beside it does not come onto it, and one that is held up on the way off takes another way round.
static func keep_clear(body: CharacterBody3D, wide: float, desired: Vector3, pace: float, spin: float) -> Vector3:
	var id := body.get_instance_id()
	var leaves := in_exit(body.global_position)
	var go := desired
	for line: Vector3 in [_roll, _way]:
		if line == Vector3.ZERO:
			continue
		var off := Vector3(body.global_position.x - _ball_at.x, 0.0, body.global_position.z - _ball_at.z)
		var ahead := off.dot(line)
		var side := line.cross(Vector3.UP)
		var across := off.dot(side)
		var clear := absf(across) - wide - Tuning.RADIUS - WAY_SPARE_M
		if ahead > 0.0 and ahead < WAY_M and clear < 1.0:
			side *= signf(across) if absf(across) > 0.1 else spin
			go -= side * minf(go.dot(side), 0.0)
			if clear < 0.0:
				go = side * pace
				leaves = true
	if not leaves or go.length() < 0.5:
		_detours.erase(id)
		return go
	var t := now()
	var held: Dictionary = _detours.get(id, {})
	if held.is_empty():
		_detours[id] = {"way": Vector3.ZERO, "until": -INF, "free_at": t}
		return go
	if t < held.until:
		return held.way * pace
	if not body.is_on_wall() or body.get_real_velocity().slide(Vector3.UP).length() > pace * PRESSED_SHARE:
		held.free_at = t
	elif t - held.free_at >= ticks(PRESSED_S):
		held.free_at = t
		for turn: float in DETOURS:
			var way := go.normalized().rotated(Vector3.UP, turn * spin)
			if not body.test_move(body.global_transform.translated(Vector3.UP * 0.3), way * DETOUR_M):
				held.way = way
				held.until = t + ticks(DETOUR_S)
				return way * pace
	return go


# On a mount the way out is where the launch goes. On the ground it is the open
# side: furthest from bodies, with room to run, and then left where it is.
static func choose_exit(launch: Vector3, bodies: Array, room: Callable) -> void:
	if not _stopped:
		return
	if _mounted and Vector2(launch.x, launch.z).length() > 0.2:
		var yaw := atan2(launch.x, launch.z)
		if _exit_yaw == INF or absf(angle_difference(_exit_yaw, yaw)) > EXIT_TURN:
			_exit_yaw = yaw
		return
	if _exit_yaw != INF:
		return
	var bearings: Array = []
	for point in bodies:
		if Vector2(point.x - _ball_at.x, point.z - _ball_at.z).length() < EXIT_REACH:
			bearings.append(yaw_to(point))
	var best := -INF
	for i in EXIT_STEPS:
		var yaw := TAU * float(i) / float(EXIT_STEPS) - PI
		var clear := PI
		for bearing in bearings:
			clear = minf(clear, absf(angle_difference(yaw, bearing)))
		var score := clear / PI + 2.0 * clampf(float(room.call(yaw)) / EXIT_REACH, 0.0, 1.0)
		if score > best + 0.0001:
			best = score
			_exit_yaw = yaw
