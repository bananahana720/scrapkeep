extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := 1.2
const BANK := Vector2(76, -124)
const BOWL := Vector2(0, -187)
const RAMP := Vector2(0, -114)
const BANK_RADIUS := 22.0
const BOWL_RADIUS := 24.0
enum Approach { STRAIGHT, BANK, BOWL, THROW, FED }

# The winch yields to the rider. Use the combat door for the hit, but
# don't leave a solid kinematic body across the takeoff or the runout.
class GatePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var contact := false

	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		result["gain"] = 0.0
		if contact and hit.kind == "ram":
			result["part"] = hit.point
			result["full"] = true
			result["glance"] = false
			result["shatter"] = true
			result["dealt"] = float(hit.hp) / chunks
		return result

	func apply(result: Dictionary, frame: int) -> void:
		if contact and result.get("shatter", false) and chunks > 0:
			chunks -= 1
			shatter_frame = frame
			contact = false


var approach := Approach.STRAIGHT
var count := Count.new()
var vent := Vent.new()
var _grace := 0.0
var riding := false
var timber := false
var _running := false
var _struck := false
var _entry_speed := 0.0
var changeover := 0.0
var _recoil := 0.0
var _reach := 0.0
var _curl := 0.0
var _returning := false
var _clock := 0.0
var _view
var _trace := OS.has_environment("DAM_TRACE")
var _after: Array[Dictionary] = []
var _source := ""


func install(w) -> void:
	w.replace_posture(GatePosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("plate_name", "Dam Warden")
	w.set_meta("guardless", true)
	# At the outside doors the beacon circle starts halfway up the ride.
	# Wake at the run-up so the first visible sheet already supports a roll.
	w.set_meta("engage_radius", 82.0)
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.set_meta("warden_hint", "")


func bind_winch(view) -> void:
	_view = view


func jam_gates(seconds: float) -> void:
	count.jam(seconds)


func sheet_live() -> bool:
	return count.live() and approach in [Approach.STRAIGHT, Approach.FED]


func crest(w) -> Vector3:
	# The runaway drum drags low upstream of the reward arches.
	var last := count.phase == 3
	return Vector3(w.home.x + count.lane * Count.PITCH, Count.RUNOUT_RISE if last else Count.RISE, w.home.z - (42.0 if last else 12.0))


func foot(w) -> Vector3:
	var at := crest(w) + Vector3.FORWARD * Count.RUN
	at.y = w.terrain.height(at.x, at.z)
	return at


func mount_offset(w, _time: float) -> Vector3:
	var point := crest(w)
	point.x = w.home.x + count.travel() + _reach
	point.z += _recoil * 2.0
	# Hold the drum above the approach. Pay out the last few metres
	# only when the rider comes under it, including on the low exit.
	var gap: float = point.z - w.fleet.ctx.player.shown_position().z
	var high := 15.5 + 4.0 * smoothstep(12.0, 45.0, gap)
	point.y = lerpf(point.y, high, smoothstep(4.0, 12.0, gap)) + _recoil * 11.0
	return point - w.home - (w.family_point_at() - w.global_position)


func route_point(w, side := 1) -> Vector3:
	var spot := RAMP
	if approach == Approach.BANK:
		spot = Vector2(BANK.x * side, BANK.y)
	elif approach == Approach.BOWL:
		spot = BOWL
	var x: float = w.home.x + spot.x
	var z: float = w.home.z + spot.y
	return Vector3(x, w.terrain.height(x, z) + 0.5, z)


func plate_targets(w) -> Array[Dictionary]:
	match approach:
		Approach.BANK:
			return [{"at": route_point(w), "what": "bank"}, {"at": route_point(w, -1), "what": "bank"}]
		Approach.BOWL:
			return [{"at": route_point(w), "what": "bowl"}]
		Approach.THROW:
			return [{"at": route_point(w), "what": "ramp"}]
	return []


func plate_reading(_w) -> Dictionary:
	match approach:
		Approach.BANK:
			return {"mount": "dam_face", "route": "bank"}
		Approach.BOWL:
			return {"mount": "dam_face", "route": "bowl"}
		Approach.THROW:
			return {"mount": "dam_face", "route": "ramp"}
	return {"mount": "dam_face", "open": sheet_live()}


func _feed(w, ball: Vector3, velocity: Vector3) -> void:
	var at := Vector2(ball.x - w.home.x, ball.z - w.home.z)
	match approach:
		Approach.BANK:
			if Vector2(absf(at.x), at.y).distance_to(BANK) > BANK_RADIUS:
				return
			count.feed(1 if at.x > 0.0 else -1)
			approach = Approach.FED
		Approach.BOWL:
			if at.distance_to(BOWL) > BOWL_RADIUS:
				return
			approach = Approach.THROW
			count.feed(0)
		Approach.THROW:
			if velocity.z < 6.0 or absf(at.x) > 24.0 or absf(at.y - RAMP.y) > 13.0:
				return
			# The ramp's updraft only lifts. Steering and forward speed
			# belong to the rider, even at an oblique entrance.
			w.fleet.ctx.player.add_external_accel(Vector3.UP * 110.0)
			if velocity.y < 11.0:
				return
			approach = Approach.FED
		_:
			return
	if _view != null:
		_view.burst(ball)
	_log(w, "throw" if approach == Approach.FED and count.phase == 3 else "valve")


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	var pouring := sheet_live()
	var before := count.lamps()
	count.approach(crest(w).z - Count.RUN - ball.z, ball.x - w.home.x, v)
	if not ctx.flow.engaged() or w.hp <= 0.0:
		if _view != null:
			_view.pose(w, self)
			if count.lamps() < before:
				_clunk(w)
		return
	if not _running:
		_running = true
		_log(w, "start")
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
	_clock += delta
	changeover = maxf(0.0, changeover - delta)
	_bank(player, ball - w.home, Vector3(v.x, 0.0, v.z))
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	# When all three doors open the drum can pay out across the whole
	# rail. Move the machine to meet the rider, keeping contact physical.
	var side := 33.0 if count.jammed else (22.0 if count.phase == 1 else Count.SPAN)
	var target := clampf(ball.x - w.home.x, -33.0, 33.0)
	var across := clampf(target - count.lane * Count.PITCH, -side, side) if riding else 0.0
	_reach = move_toward(_reach, across, (38.0 if count.jammed else 24.0) * delta)
	_grace = maxf(0.0, _grace - delta)
	_pressure(w, delta, ball, v)
	var cycle := count.turns
	_feed(w, ball, v)
	if approach not in [Approach.BANK, Approach.BOWL]:
		count.advance(delta, ball.x - w.home.x)
	if cycle != count.turns:
		_reset_sheet(w)
	if count.lamps() < before or (cycle != count.turns and count.helped):
		_clunk(w)
	if _view != null:
		_view.pose(w, self)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and _clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	var base := foot(w)
	var rel := ball - base
	var wide := 42.0 if count.jammed else (12.0 if count.phase == 1 else Count.SPAN)
	var speed := Vector2(v.x, v.z).length()
	var offset := rel.x - _reach if riding and not count.jammed else rel.x
	if absf(offset) > wide or rel.z > Count.RUN + 1.0 or rel.z < -18.0:
		_leave(w)
		return
	# The first ripple reaches a running ball before the falling lip.
	# No steering force. A crosswise roll stays crosswise.
	if rel.z < 0.0 and count.time > 1.0 and speed > 8.0 and v.z > 5.0 and speed < 19.0:
		player.add_external_accel(Vector3(v.x, 0, v.z).normalized() * 38.0)
	if not sheet_live():
		return
	# The breaking wave hits once, where the rim was. The water
	# behind it is the ride, not a lingering floor attack.
	if count.phase > 1 and not pouring and Count.in_splash(rel):
		_hurt(w, "water")
	if count.phase == 2 and timber and count.time < Count.COUNT + TIMBER_TIME:
		var log_at := log_position(w)
		# A rider's bow wave reaches the rack before the lens can.
		var bow := 7.0 if (riding or Count.skims(speed)) and v.z > 0.0 else 2.0
		if absf(ball.x - log_at.x) < 8.0 and absf(ball.z - log_at.z) < bow and absf(ball.y - log_at.y) < 3.5:
			timber = false
			if riding or Count.skims(speed):
				ctx.run.add_scrap(12, ball)
				if _view != null:
					_view.break_timber(log_at)
				_log(w, "smash")
			elif not _struck:
				_hurt(w, "timber")
	if rel.z < 0.0:
		return
	if not Count.skims(speed) and not riding:
		return
	if v.z <= 0.0:
		_leave(w)
		return
	if not riding:
		if rel.z > Count.RUN - 7.0 or rel.y > Count.RISE:
			return
		riding = true
		_entry_speed = speed
		w.fleet.events().world_fact.emit("ride_sheet", ball)
		_log(w, "ride")
	var distance := Count.RUN - rel.z
	var ground := lerpf(base.y + Tuning.RADIUS, 0.0, rel.z / Count.RUN)
	var lift := Count.lift(distance, ball.y - ground, v, player.tuning.f("gravity"), crest(w).y)
	var skim := Vector3(v.x, 0, v.z).normalized() * clampf((_entry_speed - speed) * 8.0, 0.0, 16.0)
	player.add_external_accel(lift + skim)
	if ball.distance_to(w.family_point_at()) <= CORE_RADIUS + Tuning.RADIUS:
		var posture: GatePosture = w.posture_model()
		posture.contact = true
		w.fleet.combat.strike(w, "ram", speed * player.heft(), w.family_point())
		posture.contact = false


func in_backwash() -> bool:
	return _returning or _curl != 0.0


# Two curved banks feed one another. At the doors the backwash curls
# across the yard. At the lower lip it turns uphill again. The pressure
# normal to the roll bends it without spending its forward speed.
func _bank(player, at: Vector3, flat: Vector3) -> void:
	if absf(at.x) > 48.0 or at.z < -118.0:
		_curl = 0.0
		_returning = false
		return
	var speed := flat.length()
	var dir := flat.normalized()
	if _returning and approach in [Approach.BANK, Approach.BOWL] and at.z < -16.0:
		_returning = false
		_curl = 0.0
	if _curl == 0.0:
		if at.z >= -10.0 and not _returning:
			_returning = true
			if dir.z > -0.9 and speed >= 1.0:
				_curl = -1.0 if at.x > 0.0 else 1.0
		elif _returning and (at.z <= -90.0 or (at.z < -12.0 and dir.z > 0.65 and speed > 10.0)):
			_returning = false
			if dir.z <= 0.65:
				_curl = 1.0 if at.x > 0.0 else -1.0
	var out := -1.0 if _returning else 1.0
	if _curl != 0.0 and dir.z * out >= 0.995:
		_curl = 0.0
	if _curl != 0.0:
		var bend := Vector3(dir.z, 0.0, -dir.x) * _curl
		player.add_external_accel(bend * clampf(speed * speed / 10.5, 0.0, 160.0))
	if (in_backwash() or (count.phase > 1 and speed > 6.0)) and not player.intent.brake_held:
		if _returning and speed < 5.0:
			dir = Vector3.FORWARD
		player.add_external_accel(dir * clampf((25.0 - speed) * 5.0, 0.0, 35.0))


func log_position(w) -> Vector3:
	var t := clampf((count.time - Count.COUNT) / TIMBER_TIME, 0.0, 1.0)
	return foot(w) + Vector3(0, 1.0 + Count.RISE * pow(1.0 - t, 2), Count.RUN * (1.0 - t) - 5.0 * t)


func on_chunk_lost(w, left: int) -> void:
	_log(w, "win" if left == 0 else "chunk")
	riding = false
	if left == 0:
		if _view != null:
			_view.release(w.world_root)
		return
	changeover = 0.85
	_recoil = 1.0
	count.lose_chunk()
	approach = Approach.BANK if left == 2 else Approach.BOWL
	_reset_sheet(w)


func _reset_sheet(w) -> void:
	_leave(w)
	_struck = false
	timber = count.phase == 2
	_log(w, "reset")


func _leave(w) -> void:
	if riding:
		_log(w, "miss")
	riding = false


func _pressure(w, delta: float, ball: Vector3, velocity: Vector3) -> void:
	if count.phase == 1:
		return
	var active := vent.remaining > 0.0
	if vent.step(delta, ball):
		_hurt(w, "steam")
	if active and vent.remaining == 0.0 and _view != null:
		_view.burst(vent.centre)
	if vent.cooldown > 0.0 or riding:
		return
	var at := vent.predict(ball, velocity)
	if absf(at.x - w.home.x) > 110.0 or at.z < w.home.z - 215.0 or at.z > w.home.z - 9.0:
		return
	at.y = w.terrain.height(at.x, at.z)
	vent.arm(at)
	if _view != null:
		_view.whistle(at)
	_log(w, "vent")


func _hurt(w, kind: String) -> void:
	if _grace > 0.0:
		return
	_grace = 0.8
	if kind != "steam":
		_struck = true
	var pilot = w.fleet.ctx.player
	var push := Vector3(0, 3, -9)
	if kind == "steam":
		var away: Vector3 = pilot.shown_position() - vent.centre
		away.y = 0.0
		push = away.normalized() * 9.0 + Vector3.UP * 4.0
	_source = kind
	w.deal_big_hit(DamageRule.shove(pilot.planar_velocity(), push))
	_source = ""


func _record_hit(amount: float, source: String, w) -> void:
	if not is_instance_valid(w):
		return
	var event := "hit_%s_%.2f" % [_source if _source else source.replace(" ", "-"), amount]
	_log(w, event)
	_after.append({"event": "after_" + event, "at": _clock + 0.12})


func _clunk(w) -> void:
	if _view != null:
		_view.clunk(self, w)
	_log(w, "lamp")


func _log(w, event: String) -> void:
	if not _trace:
		return
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var v: Vector3 = w.fleet.ctx.player.body().linear_velocity
	var run = w.fleet.ctx.run
	print("SLUICE %d %.3f %d %s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %d %.2f %.2f" % [
		Engine.get_process_frames(), _clock, count.phase, event, run.hp, Vector2(v.x, v.z).length(),
		ball.x, ball.y, ball.z, v.x, v.y, v.z, count.lane, count.time, run.max_hp])
