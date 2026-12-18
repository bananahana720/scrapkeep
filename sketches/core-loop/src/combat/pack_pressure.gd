extends RefCounted

const W1 := [1.0, 1.0, 0.0, 0.0, 0.0, 0.0]
const HALF_W1 := [0.5, 0.5, 1.0, 1.0, 1.0, 1.0]

const PRESETS := {
	"A": {"pack.lead_by_stage": W1},
	"B": {"pack.crew_extra_by_stage": W1, "pack.rest_by_stage": HALF_W1},
	"C": {"pack.flank_by_stage": W1},
	"D": {"ground.churn_by_stage": W1},
	"E": {"hazard.boil_by_stage": [2.0, 2.0, 0.0, 0.0, 0.0, 0.0]},
}

const PRESSURE_CUE_S := 0.5
const MAX_LEAD_S := 2.5
const MAX_TURN := 2.5
const TURN_SMOOTH_S := 0.3
const MIN_TURN_SPEED := 3.0
const LEAD_FADE_FROM := 0.85

const STEADY_SPREAD_DEG := 10.0
const UNSTEADY_SPREAD_DEG := 20.0
const BOSS_MAX_LEAD_S := 4.0
const LEAD_TELL_FULL := 1.0
const LEAD_TELL_NONE := 0.6
const LEAD_SOLVE_STEPS := 3
const RIBBON_MIN_SPEED := 6.0
const RIBBON_CLOSE_R := 8.5
const RIBBON_FAR_R := 22.0
const RIBBON_FAR_FADE := 14.0
const RIBBON_AHEAD_S := 0.22
const RIBBON_HALF_W := 2.2
const RIBBON_LANE_STEP := 1.1
const RIBBON_CURVE_GAIN := 1.4
const STALL_PRESS_SPEED := 4.5
const STALL_PRESS_RANGE := 26.0
const STALL_PRESS_MAX_MULT := 1.16

static var lead_plant := ""


class HeadingRecord:
	const SAMPLE_S := 0.1
	const SAMPLES := 11
	var headings := PackedFloat32Array()
	var newest := -1
	var count := 0
	var _since := 0.0

	func _init() -> void:
		headings.resize(SAMPLES)

	func clear() -> void:
		newest = -1
		count = 0
		_since = 0.0

	func push(heading: float, dt: float) -> void:
		_since += dt
		if count > 0 and _since < SAMPLE_S:
			return
		_since = 0.0
		newest = (newest + 1) % SAMPLES
		headings[newest] = heading
		count = mini(count + 1, SAMPLES)

	func spread(now: float) -> float:
		if count < SAMPLES:
			return INF
		var widest := 0.0
		for h in headings:
			if is_nan(h):
				return INF
			widest = maxf(widest, absf(wrapf(h - now, -PI, PI)))
		return widest


static var _frame := -1
static var _heading := 0.0
static var _turn := 0.0
static var _have_heading := false
static var _cruise := 0.0
static var _record := HeadingRecord.new()


static func reset_for_tests() -> void:
	lead_plant = ""
	_frame = -1
	_heading = 0.0
	_turn = 0.0
	_have_heading = false
	_cruise = 0.0
	_record.clear()


static func tune_spec(value: String, unknown: Array = []) -> String:
	var merged := {}
	for letter in value.to_upper().split("+", false):
		var key := letter.strip_edges()
		if not PRESETS.has(key):
			unknown.append(key)
			continue
		merged.merge(PRESETS[key], true)
	var pairs: Array[String] = []
	for k in merged:
		pairs.append("%s=%s" % [k, "/".join((merged[k] as Array).map(func(x): return str(x)))])
	return ",".join(pairs)


static func crew_row(stage: int) -> Dictionary:
	return {
		"lead": ChallengeDials.by_stage_or("pack.lead_by_stage", stage, 0.0),
		"lead_cruise": ChallengeDials.by_stage_or("pack.lead_cruise_by_stage", stage, 1.0),
		"rest": ChallengeDials.by_stage("pack.rest_by_stage", stage),
		"flank": ChallengeDials.by_stage_or("pack.flank_by_stage", stage, 0.0),
	}


static func lead_now(pressure: Dictionary, target) -> float:
	var lead := float(pressure.get("lead", 0.0))
	var keep := float(pressure.get("lead_cruise", 1.0))
	if lead <= 0.0 or keep >= 1.0 or _cruise <= 0.0:
		return lead
	var pace: float = target.planar_velocity().length() / _cruise
	return lead * lerpf(1.0, keep, clampf((pace - LEAD_FADE_FROM) / (1.0 - LEAD_FADE_FROM), 0.0, 1.0))


static func crew_extra(stage: int) -> int:
	return maxi(0, int(round(ChallengeDials.by_stage_or("pack.crew_extra_by_stage", stage, 0.0))))


static func predict(target, seconds: float) -> Vector3:
	return _carry(target.ball_position(), target.planar_velocity(), clampf(seconds, 0.0, MAX_LEAD_S))


static func predict_from(at: Vector3, v: Vector3, seconds: float) -> Vector3:
	return _carry(at, v, clampf(seconds, 0.0, MAX_LEAD_S))


static func _carry(at: Vector3, v: Vector3, t: float) -> Vector3:
	var w := _turn
	if absf(w) < 0.05:
		return at + v * t
	var phi := w * t
	var a := sin(phi)
	var b := 1.0 - cos(phi)
	return at + Vector3(v.x * a - v.z * b, 0.0, v.x * b + v.z * a) / w


static func lead_aim(target, from: Vector3, tell: float, travel_speed := 0.0, reach := 0.0, body := 0.0) -> Vector3:
	var at: Vector3 = target.ball_position()
	var v: Vector3 = target.planar_velocity()
	if travel_speed > 0.0 and v.length() >= travel_speed:
		return at
	var share := _lead_share(v) * clampf((tell - LEAD_TELL_NONE) / (LEAD_TELL_FULL - LEAD_TELL_NONE), 0.0, 1.0)
	if share <= 0.0:
		return at
	var aim := at
	for i in LEAD_SOLVE_STEPS:
		var t := tell
		if travel_speed > 0.0:
			t += maxf(0.0, Vector2(aim.x - from.x, aim.z - from.z).length() - reach) / travel_speed
		aim = _carry(at, v, clampf(t, 0.0, BOSS_MAX_LEAD_S))
	return _stop_at_body(at.lerp(aim, share), from, at, body)


static func _stop_at_body(led: Vector3, from: Vector3, at: Vector3, body: float) -> Vector3:
	if body <= 0.0:
		return led
	var a := Vector2(at.x - from.x, at.z - from.z)
	var d := Vector2(led.x - at.x, led.z - at.z)
	if a.length() <= body:
		return at
	var len2 := d.length_squared()
	if len2 <= 0.0:
		return led
	var b := a.dot(d)
	var disc := b * b - len2 * (a.length_squared() - body * body)
	if disc < 0.0:
		return led
	var t := (-b - sqrt(disc)) / len2
	if t < 0.0 or t > 1.0:
		return led
	return at.lerp(led, t)


static func _lead_share(v: Vector3) -> float:
	if lead_plant == "full":
		return 1.0
	if lead_plant == "none":
		return 0.0
	if Vector2(v.x, v.z).length() < MIN_TURN_SPEED:
		return 0.0
	var spread := rad_to_deg(_record.spread(atan2(v.z, v.x)))
	return clampf((UNSTEADY_SPREAD_DEG - spread) / (UNSTEADY_SPREAD_DEG - STEADY_SPREAD_DEG), 0.0, 1.0)


static func turn_rate() -> float:
	return _turn


static func observe(v: Vector3, cruise := 0.0) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _frame:
		_cruise = cruise
		return
	var fresh := frame != _frame + 1
	_frame = frame
	# Godot _physics_process ticks at physics_ticks_per_second under Engine.time_scale, so scale dt by time_scale.
	observe_tick(v, Engine.time_scale / float(Engine.physics_ticks_per_second), cruise, fresh)


static func observe_tick(v: Vector3, dt: float, cruise := 0.0, fresh := false) -> void:
	_cruise = cruise
	if fresh:
		_have_heading = false
		_turn = 0.0
		_record.clear()
	var speed := Vector2(v.x, v.z).length()
	var heading := atan2(v.z, v.x)
	_record.push(heading if speed >= MIN_TURN_SPEED else NAN, dt)
	if speed < MIN_TURN_SPEED:
		_have_heading = false
		_turn = move_toward(_turn, 0.0, dt * MAX_TURN)
		return
	if _have_heading:
		var raw := clampf(wrapf(heading - _heading, -PI, PI) / dt, -MAX_TURN, MAX_TURN)
		_turn = lerpf(_turn, raw, 1.0 - exp(-dt / TURN_SMOOTH_S))
	_heading = heading
	_have_heading = true


static func ribbon_active(target, dist: float) -> bool:
	if target == null or dist <= RIBBON_CLOSE_R or not target.has_method("planar_velocity"):
		return false
	var pv: Vector3 = target.planar_velocity()
	return Vector2(pv.x, pv.z).length() >= RIBBON_MIN_SPEED


static func stall_press_mult(target, from: Vector3) -> float:
	if target == null or not target.has_method("planar_velocity") or not target.has_method("ball_position"):
		return 1.0
	var pv: Vector3 = target.planar_velocity()
	var speed := Vector2(pv.x, pv.z).length()
	if speed >= STALL_PRESS_SPEED:
		return 1.0
	var at: Vector3 = target.ball_position()
	var dx := at.x - from.x
	var dz := at.z - from.z
	if dx * dx + dz * dz > STALL_PRESS_RANGE * STALL_PRESS_RANGE:
		return 1.0
	var stall_t := 1.0 - clampf(speed / STALL_PRESS_SPEED, 0.0, 1.0)
	return lerpf(1.0, STALL_PRESS_MAX_MULT, stall_t)


static func carve_ribbon_desired(at: Vector3, target, serial: int, pace: float, to_ball: Vector3) -> Vector3:
	if to_ball.length_squared() < 0.0001:
		return Vector3.ZERO
	var straight := to_ball.normalized() * pace
	var dist := to_ball.length()
	if not ribbon_active(target, dist):
		return straight
	var pv: Vector3 = target.planar_velocity()
	var flat_v := Vector3(pv.x, 0.0, pv.z)
	var speed := flat_v.length()
	if speed < RIBBON_MIN_SPEED:
		return straight
	var fwd := flat_v / speed
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var lane_sign := -1.0 if (serial & 1) == 0 else 1.0
	var tier := float((serial >> 1) % 3)
	var turn_bias := clampf(_turn / MAX_TURN, -1.0, 1.0)
	var width := RIBBON_HALF_W + tier * RIBBON_LANE_STEP + turn_bias * lane_sign * RIBBON_CURVE_GAIN
	var ahead := predict(target, RIBBON_AHEAD_S)
	var goal := ahead + side * (lane_sign * maxf(1.2, width))
	var offset := Vector3(goal.x - at.x, 0.0, goal.z - at.z)
	if offset.length_squared() < 0.25:
		return straight
	var near_blend := clampf((dist - RIBBON_CLOSE_R) / 6.0, 0.0, 1.0)
	var far_blend := 1.0 - clampf((dist - RIBBON_FAR_R) / RIBBON_FAR_FADE, 0.0, 1.0)
	return straight.lerp(offset.normalized() * pace, near_blend * far_blend)


static func is_harpooned_by(enemy: Node, player) -> bool:
	if enemy == null or player == null or not is_instance_valid(player):
		return false
	var kit = player.get("kit")
	if kit == null:
		return false
	return bool(kit.hooked) and bool(kit.on_body) and kit.anchor_body == enemy


static func is_winching_enemy(enemy: Node, player) -> bool:
	return is_harpooned_by(enemy, player) and bool(player.get("kit").winching)
