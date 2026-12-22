extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := 1.2
# A ball flung out of the powerhouse needs no water: from this speed the first piece goes at a plain hit.
# The drum is hauled across to bar the way of anything that fast, this far along the rail and out into the yard.
const FLUNG := 28.0
const BAR_REACH := 34.0
const BAR_SPEED := 45.0
const BAR_AHEAD := 1.6
# Where the first piece's steam comes up, in metres from home: round the spot where a waiting ball stands.
const LEAKS := [Vector3(0, 0, -63), Vector3(-9, 0, -59), Vector3(9, 0, -59)]
const LEAK_AT := 1.6
# A ball that waits this long, slower than this, has the next steam under it, whichever piece hangs.
const WAITS := 4.0
const WAITING_SPEED := 5.0

# What one blow takes off a piece, as a share of it, by the ball's speed. Thrown by the water it is a whole
# piece from WHOLE up. Without the machine's help, off the hook or out of a jump, never more than half.
const WHOLE := 24.0
const HALF := 0.5
const HOOK_MIN := 8.0
# How long the water must have carried the ball for the throw to be the water's.
const CARRIED := 0.35

# The winch yields to the rider. Use the combat door for the hit, but
# don't leave a solid kinematic body across the takeoff or the runout.
class GatePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	# The blow being struck, as a share of a piece, and what is left of the piece that hangs now.
	var blow := 0.0
	var piece := 1.0

	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		result["gain"] = 0.0
		if blow > 0.0 and hit.kind == "ram":
			result["part"] = hit.point
			result["full"] = true
			result["glance"] = false
			result["shatter"] = piece - blow < 0.001
			result["crack"] = not result["shatter"]
			result["dealt"] = float(hit.hp) * minf(blow, piece) / (piece + chunks - 1)
		return result

	func apply(result: Dictionary, frame: int) -> void:
		if blow <= 0.0 or chunks <= 0:
			return
		if result.get("shatter", false):
			chunks -= 1
			piece = 1.0
			cracked = false
			shatter_frame = frame
		elif result.get("crack", false):
			piece -= blow
			cracked = true
		blow = 0.0


var count := Count.new()
var vent := Vent.new()
var riding := false
var timber := false
var changeover := 0.0
var _running := false
var _struck := false
var _entry_speed := 0.0
var _recoil := 0.0
var _reach := 0.0
var _bar := Vector3.ZERO
var _carried := 0.0
var _touching := false
var _leaked := -1
var _wave: Node3D
var _waited := 0.0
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
	return count.live()


func water_height(at: Vector3) -> float:
	return _view.water_height(at) if _view != null else -INF


func crest(w) -> Vector3:
	var at: Vector3 = count.crest()
	return Vector3(w.home.x + at.x, at.y, w.home.z + at.z)


func foot(w) -> Vector3:
	var at := crest(w) - count.way() * Count.RUN
	at.y = w.terrain.height(at.x, at.z)
	return at


# The gate the water of this ride comes out of.
func gate_at(w) -> Vector3:
	return Vector3(w.home.x + count.lane * Count.PITCH, 0.0, w.home.z + 19.0)


func mount_offset(w, _time: float) -> Vector3:
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var point: Vector3 = w.home + count.drum()
	point.y = count.drum().y
	var ahead := count.way()
	point += Vector3(ahead.z, 0.0, -ahead.x) * _reach + ahead * _recoil * 2.0
	# Hold the drum above the approach. Pay out the last few metres only when the rider comes under it.
	# Broken loose it drags low through the river, and is hauled clear while the gates are shut.
	var gap: float = (point - ball).dot(ahead)
	var high := 15.5 + 4.0 * smoothstep(12.0, 45.0, gap)
	if count.phase == 3:
		point.y = lerpf(high, point.y, smoothstep(Count.COUNT - 0.6, Count.COUNT, count.time))
	else:
		point.y = lerpf(point.y, high, smoothstep(4.0, 12.0, gap))
	point.y += _recoil * 11.0
	return point + _bar - w.home - (w.family_point_at() - w.global_position)


func plate_reading(_w) -> Dictionary:
	return {"mount": "dam_face"}


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	var pouring := sheet_live()
	var before := count.lamps()
	count.approach(crest(w).z - Count.RUN - ball.z, ball.x - w.home.x, v)
	if not ctx.flow.engaged() or w.hp <= 0.0:
		if count.alone and w.hp > 0.0:
			count.run_alone(delta)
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
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	var cycle := count.turns
	count.advance(delta, ball.x - w.home.x)
	if cycle != count.turns:
		count.meet()
		_reset_sheet(w)
	if count.lamps() < before or (cycle != count.turns and count.helped):
		_clunk(w)
	var base := foot(w)
	var ahead := count.way()
	var rel := count.ride_frame(ball - w.home)
	rel.y = ball.y - base.y
	var along := v.dot(ahead)
	var speed := Vector2(v.x, v.z).length()
	# Move the machine to meet the rider, keeping contact physical. Loose on its cable it meets nobody.
	var side: float = [22.0, Count.SPAN, 0.0][count.phase - 1]
	_reach = move_toward(_reach, clampf(rel.x, -side, side) if riding else 0.0, 24.0 * delta)
	_bar = _bar.move_toward(_barring(w, ball, v), BAR_SPEED * delta)
	_mark_wave(w)
	_pressure(w, delta, ball, v)
	if _view != null:
		_view.pose(w, self)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and _clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	if sheet_live() and not pouring:
		# The gate wave falls once, where the mark lay. The water behind it is the ride, not a floor attack.
		if is_instance_valid(_wave) and _wave.contains(ball):
			_struck = true
			_hurt(w, "water", Vector3.UP * 3.0 - ahead * 9.0)
		_clear_wave()
	if _strikes(w, ball, speed):
		return
	var wide := 42.0 if count.jammed else (12.0 if count.phase == 1 else Count.SPAN)
	var offset := rel.x - _reach if riding and not count.jammed else rel.x
	if absf(offset) > wide or rel.z > Count.RUN + 1.0 or rel.z < -Count.RUN_UP:
		_leave(w)
		return
	if not sheet_live():
		return
	if timber and count.time < Count.COUNT + TIMBER_TIME:
		var log_at := log_position(w)
		var gap := ball - log_at
		var over := absf(gap.dot(ahead))
		# A rider's bow wave reaches the rack before the lens can.
		var bow := 7.0 if (riding or Count.skims(speed)) and along > 0.0 else 2.0
		if absf(gap.dot(Vector3(ahead.z, 0, -ahead.x))) < 8.0 and over < bow and absf(gap.y) < 3.5:
			timber = false
			if riding or Count.skims(speed):
				ctx.run.add_scrap(12, ball)
				if _view != null:
					_view.break_timber(log_at)
				_log(w, "smash")
			elif not _struck:
				_struck = true
				_hurt(w, "timber", Vector3.UP * 3.0 - ahead * 9.0)
	if rel.z < 0.0:
		return
	if not Count.skims(speed) and not riding:
		return
	if along <= 0.0:
		_leave(w)
		return
	if not riding:
		if rel.z > Count.RUN - 7.0 or rel.y > Count.RISE:
			return
		riding = true
		_carried = 0.0
		_entry_speed = speed
		w.fleet.events().world_fact.emit("ride_sheet", ball)
		_log(w, "ride")
	var ground := lerpf(base.y + Tuning.RADIUS, 0.0, rel.z / Count.RUN)
	var lift := Count.lift(Count.RUN - rel.z, ball.y - ground, Vector3(0, v.y, along), player.tuning.f("gravity"), crest(w).y)
	var skim := Vector3(v.x, 0, v.z).normalized() * clampf((_entry_speed - speed) * 8.0, 0.0, 16.0)
	player.add_external_accel(lift + skim)
	if lift.y > 0.0 and not player.kit.hooked:
		_carried += delta


# One pass, one blow. True when it took the piece off.
func _strikes(w, ball: Vector3, speed: float) -> bool:
	var gap := ball.distance_to(w.family_point_at()) - CORE_RADIUS - Tuning.RADIUS
	if gap > 0.0:
		_touching = _touching and gap < 2.0
		return false
	if _touching or speed < HOOK_MIN:
		return false
	_touching = true
	var hooked: bool = w.fleet.ctx.player.kit.hooked
	var share := blow_share(speed, not hooked and riding and _carried >= CARRIED, not hooked and count.phase == 1)
	var posture: GatePosture = w.posture_model()
	var hung := posture.chunks
	posture.blow = share
	w.fleet.combat.strike(w, "ram", speed * w.fleet.ctx.player.heft(), w.family_point())
	posture.blow = 0.0
	if posture.chunks < hung:
		return true
	_recoil = maxf(_recoil, share * 0.7)
	if _view != null:
		_view.dent(ball)
	_log(w, "dent_%.2f" % share)
	return false


# `watered`: the water carried the ball up to the drum. `flung`: nothing but its own flight did, before the
# first piece fell, so at powerhouse speed the turbine threw it.
static func blow_share(speed: float, watered: bool, flung: bool) -> float:
	if flung and speed >= FLUNG:
		return 1.0
	if watered:
		return lerpf(HALF, 1.0, clampf(inverse_lerp(Count.SKIM, WHOLE, speed), 0.0, 1.0))
	return HALF * clampf(speed / WHOLE, 0.0, 1.0)


# How far the drum leaves its place to bar a flung ball: onto the ball's own line, never the other way round.
func _barring(w, ball: Vector3, v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	var speed := flat.length()
	if count.phase != 1 or speed < FLUNG:
		return Vector3.ZERO
	var place := crest(w)
	var dir := flat / speed
	var run := Vector3(place.x - ball.x, 0.0, place.z - ball.z).dot(dir)
	if run <= 0.0 or run > speed * BAR_AHEAD + BAR_REACH:
		return Vector3.ZERO
	var spot := ball + dir * run
	var fall := run / speed
	spot.y = clampf(ball.y + v.y * fall - 13.0 * fall * fall, CORE_RADIUS, place.y + 5.0)
	var now: Vector3 = w.family_point_at() - _bar
	var haul := spot - now
	return haul if Vector2(haul.x, haul.z).length() <= BAR_REACH else Vector3.ZERO


func log_position(w) -> Vector3:
	var t := clampf((count.time - Count.COUNT) / TIMBER_TIME, 0.0, 1.0)
	return foot(w) + Vector3.UP * (1.0 + Count.RISE * pow(1.0 - t, 2)) + count.way() * (Count.RUN * (1.0 - t) - 5.0 * t)


func on_chunk_lost(w, left: int) -> void:
	_log(w, "win" if left == 0 else "chunk")
	riding = false
	vent.clear()
	_clear_wave()
	if left == 0:
		if _view != null:
			_view.release(w.world_root)
		return
	changeover = 0.85
	_recoil = 1.0
	count.meet()
	count.lose_chunk()
	_reset_sheet(w)


func on_exit(_w) -> void:
	vent.clear()
	_clear_wave()


func _reset_sheet(w) -> void:
	_leave(w)
	_struck = false
	timber = count.phase == 2
	_clear_wave()
	_log(w, "reset")


func _leave(w) -> void:
	if riding:
		_log(w, "miss")
	riding = false


# The lamps' three seconds are the wave's warning: it lies where the water will fall and fills with them.
func _mark_wave(w) -> void:
	if count.time < 0.0 or sheet_live():
		return
	if not is_instance_valid(_wave):
		var ahead := count.way()
		var across := Vector3(ahead.z, 0.0, -ahead.x)
		var from := foot(w) + ahead * Count.WAVE_AT - across * Count.WAVE_WIDE * 0.5
		_wave = Telegraph.lane(w.world_root, w.terrain, Threat.Type.INSTANT, from, across, Count.WAVE_WIDE, Count.WAVE_DEEP, Count.WAVE_HIGH)
	_wave.set_progress(count.time / Count.COUNT)


func _clear_wave() -> void:
	if is_instance_valid(_wave):
		_wave.queue_free()
	_wave = null


# Steam from the pipes under the yard. While the first piece hangs it leaks from the same few joints, in time
# with the lamps, and teaches. After that, and under anyone who only waits, a valve blows where the ball will be
# if the player does nothing.
func _pressure(w, delta: float, ball: Vector3, velocity: Vector3) -> void:
	var blew := vent.remaining > 0.0
	if vent.step(delta, ball):
		var away: Vector3 = ball - vent.centre
		away.y = 0.0
		_hurt(w, "steam", away.normalized() * 9.0 + Vector3.UP * 4.0)
	if blew and vent.remaining == 0.0 and _view != null:
		_view.burst(w, vent.centre)
	_waited = _waited + delta if Vector2(velocity.x, velocity.z).length() < WAITING_SPEED else 0.0
	if vent.remaining > 0.0 or riding:
		return
	var at: Vector3
	if count.phase == 1 and _waited < WAITS:
		if _leaked == count.turns or count.time < LEAK_AT or sheet_live():
			return
		_leaked = count.turns
		at = w.home + LEAKS[count.turns % LEAKS.size()]
	else:
		if vent.cooldown > 0.0:
			return
		at = Vent.predict(ball, velocity)
		if absf(at.x - w.home.x) > 110.0 or at.z < w.home.z - 215.0 or at.z > w.home.z + 12.0:
			return
	vent.arm(w.world_root, w.terrain, at)
	if _view != null:
		_view.whistle(at)
	_log(w, "vent")


func _hurt(w, kind: String, push: Vector3) -> void:
	_source = kind
	w.deal_big_hit(push)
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
