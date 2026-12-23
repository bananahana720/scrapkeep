extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := 1.2
const TIMBER_SCRAP := 12
# How many timbers have paid, in the list of what the park has given.
const TIMBER_PAID := "warden_timber"
# Blows in quick succession get one answer.
const SHRUG := 0.9
# The yard before the gates, and how low a ball has to be to have rolled into it.
const YARD_WIDE := 48.0
const YARD_LOW := 4.0
# The last blow throws its helpers this far off and keeps them down until the river has come.
const CLEARS := 70.0
const CLEAR_FORCE := 46.0
const CLEAR_SECONDS := 4.0

# The winch yields to the rider. Use the combat door for the hit, but
# don't leave a solid kinematic body across the takeoff or the runout.
class GatePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var contact := false
	# A blow landed that the machine does not feel.
	var bounced := false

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
		else:
			bounced = true


var count := Count.new()
var vent := Vent.new()
var riding := false
var timber := false
var _broken_timbers := 0
var _running := false
var _struck := false
var _entry_speed := 0.0
var _recoil := 0.0
var _reach := 0.0
var _shrugged := SHRUG
var _touching := false
var _returning := false
var _clock := 0.0
var _view
var _trace := OS.has_environment("DAM_TRACE")
var _after: Array[Dictionary] = []
var _source := ""


func install(w) -> void:
	w.replace_posture(GatePosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("head", "dam")
	w.set_meta("guardless", true)
	# At the outside doors the beacon circle starts halfway up the ride.
	# Wake at the run-up so the first visible sheet already supports a roll.
	w.set_meta("engage_radius", 82.0)
	# Its name and the line on it need their time before that: it is announced from this far off,
	# to a faster ball from as far as these seconds before the fight take it, up to the limit.
	w.set_meta("sight_radius", 150.0)
	w.set_meta("sight_seconds", 4.5)
	w.set_meta("sight_limit", 200.0)
	# The beacon stands between the yard and the gates, right in front of its face.
	w.set_meta("hides_beacon", true)
	# An open crew job in the yard does not keep it asleep before a ball that looks at it.
	w.set_meta("starts_on_sight", true)
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.set_meta("warden_hint", "")


func bind_winch(view) -> void:
	_view = view


# The fight begins with a ball on the ground of the yard and the drum before its camera.
func in_sight_of(w, ball: Vector3) -> bool:
	if absf(ball.x - w.home.x) > YARD_WIDE or ball.y - w.terrain.height(ball.x, ball.z) > YARD_LOW:
		return false
	return _in_picture(w)


# Announced only to a camera that has the drum in its picture and nothing solid before it.
func in_plain_view(w) -> bool:
	var camera: Camera3D = w.get_viewport().get_camera_3d()
	if camera == null:
		return true
	var eye := camera.global_position
	var drum: Vector3 = w.family_point_at()
	# This far off the drum is drawn where it hangs, so looking over or under it counts as well.
	if not camera.is_position_in_frustum(drum):
		return false
	# Up to its near side: the gates it hangs before are solid too.
	var ray := PhysicsRayQueryParameters3D.create(eye, drum + drum.direction_to(eye) * CORE_RADIUS, Hitscan.WORLD)
	return w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# Only the direction counts: the drum drawn at the gates sinks or rises until the picture holds it.
static func _in_picture(w) -> bool:
	var camera: Camera3D = w.get_viewport().get_camera_3d()
	if camera == null:
		return true
	var to: Vector3 = w.family_point_at() - camera.global_position
	var ahead := -camera.global_basis.z
	var size := camera.get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(camera.fov * 0.5)) * size.x / size.y)
	return absf(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z))) < half


func jam_gates(seconds: float) -> void:
	count.jam(seconds)


func sheet_live() -> bool:
	return count.live()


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


func plate_reading(_w) -> Dictionary:
	return {"mount": "dam_face", "open": sheet_live()}


# Only a rider on the falling water reaches the drum. The water stands still once the last piece is off.
func plate_targets(w) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if sheet_live() and w.hp > 0.0:
		out.append({"at": w.family_point_at(), "what": "ram"})
	return out


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	var pouring := sheet_live()
	var before := count.lamps()
	var asleep: bool = not ctx.flow.engaged()
	if not asleep or _in_picture(w):
		count.approach(crest(w).z - Count.RUN - ball.z, ball.x - w.home.x, v)
	else:
		count.rest()
	if asleep and w.hp > 0.0 and ball.distance_to(w.family_point_at()) <= CORE_RADIUS + Tuning.RADIUS:
		w.fleet.combat.strike(w, "ram", v.length() * player.heft(), w.family_point())
	_answer(w, delta, ball)
	if asleep or w.hp <= 0.0:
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
	_bank(ball - w.home, Vector3(v.x, 0.0, v.z))
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	# When all three doors open the drum can pay out across the whole
	# rail. Move the machine to meet the rider, keeping contact physical.
	var side := 33.0 if count.jammed else (22.0 if count.phase == 1 else Count.SPAN)
	var target := clampf(ball.x - w.home.x, -33.0, 33.0)
	var across := clampf(target - count.lane * Count.PITCH, -side, side) if riding else 0.0
	_reach = move_toward(_reach, across, (38.0 if count.jammed else 24.0) * delta)
	_pressure(w, delta, ball, v)
	var cycle := count.turns
	if riding:
		count.hold(delta)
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
	var offset := rel.x - _reach if count.phase == 1 and riding and not count.jammed else rel.x
	if absf(offset) > wide or rel.z > Count.RUN + 1.0 or rel.z < -18.0:
		_leave(w)
		return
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
				_pay_timber(ctx, ball)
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


# The fight starts over after Continue, but a timber that has paid does not pay again.
func _pay_timber(ctx, at: Vector3) -> void:
	_broken_timbers += 1
	if _broken_timbers <= int(ctx.given.left_of(TIMBER_PAID, 0)):
		return
	ctx.given.take(TIMBER_PAID, _broken_timbers)
	ctx.run.add_scrap(TIMBER_SCRAP, at, "place")


# The drum shrugs off a blow or a touch that the water did not carry.
func _answer(w, delta: float, ball: Vector3) -> void:
	_shrugged += delta
	var posture: GatePosture = w.posture_model()
	var touching: bool = not riding and ball.distance_to(w.family_point_at()) <= CORE_RADIUS + Tuning.RADIUS
	var asked := posture.bounced or (touching and not _touching)
	posture.bounced = false
	_touching = touching
	# While it still swings from a blow that did count, nothing else is answered.
	if not asked or w.hp <= 0.0 or _recoil > 0.0 or _shrugged < SHRUG:
		return
	_shrugged = 0.0
	if _view != null:
		_view.shrug()
	_log(w, "shrug")


func in_backwash() -> bool:
	return _returning


# Whether the ball is on its way back from the doors, for the water in the yard.
# It ends at the lower lip, once the ball lies still or rolls uphill again. The ground alone
# turns the ball: nothing here pushes it.
func _bank(at: Vector3, flat: Vector3) -> void:
	if absf(at.x) > 48.0 or at.z <= -90.0 or (at.z < 0.0 and flat.length() < 1.0) or (at.z < -12.0 and flat.z > 10.0):
		_returning = false
	elif at.z >= -10.0:
		_returning = true


func log_position(w) -> Vector3:
	var t := clampf((count.time - Count.COUNT) / TIMBER_TIME, 0.0, 1.0)
	return foot(w) + Vector3(0, 1.0 + Count.RISE * pow(1.0 - t, 2), Count.RUN * (1.0 - t) - 5.0 * t)


func on_chunk_lost(w, left: int) -> void:
	_log(w, "win" if left == 0 else "chunk")
	riding = false
	if left == 0:
		_clear_yard(w)
		if _view != null:
			_view.release(w.world_root, w.fleet.ctx.player, w.fleet.events())
		return
	_recoil = 1.0
	count.lose_chunk()
	_reset_sheet(w)


# Nothing stands between the player and the fall.
func _clear_yard(w) -> void:
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	for helper in AttackBudget.nearby_units(ball, CLEARS, w.get_tree()):
		if helper == w or not helper.has_method("knockdown"):
			continue
		var away: Vector3 = helper.global_position - ball
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = Vector3.FORWARD
		helper.knockdown(CLEAR_SECONDS, away.normalized() + Vector3.UP * 0.4, CLEAR_FORCE)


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
	var struck := vent.step(delta, ball)
	if active and vent.remaining == 0.0:
		w.fleet.events().mark_struck.emit("dam_steam")
	if struck:
		_hurt(w, "steam")
	if active and vent.remaining == 0.0 and _view != null:
		_view.burst(vent.centre)
	if vent.cooldown > 0.0 or riding:
		return
	var at := vent.predict(ball, velocity)
	if absf(at.x - w.home.x) > 42.0 or at.z < w.home.z - 90.0 or at.z > w.home.z - 9.0:
		return
	at.y = w.terrain.height(at.x, at.z)
	vent.arm(at)
	w.fleet.events().mark_laid.emit("dam_steam", {"at": at, "r": Vent.RADIUS, "warn": Vent.WARNING})
	if _view != null:
		_view.whistle(at)
	_log(w, "vent")


# Water and timber push down the yard, steam away from its vent.
static func strike_push(kind: String, away: Vector3) -> Vector3:
	return away * 9.0 + Vector3.UP * 4.0 if kind == "steam" else Vector3(0, 3, -9)


func _hurt(w, kind: String) -> void:
	var away: Vector3 = w.fleet.ctx.player.shown_position() - vent.centre
	away.y = 0.0
	_source = kind
	w.blow_name = "dam_" + kind
	if w.deal_big_hit(strike_push(kind, away.normalized())) and kind != "steam":
		_struck = true
	w.blow_name = ""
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
