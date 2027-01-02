extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const Miss := preload("res://src/combat/dam_miss.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Phrase := preload("res://src/combat/dam_phrase.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := Count.TIMBER_TIME
const TIMBER_SCRAP := 12
# How many timbers have paid, in the list of what the park has given.
const TIMBER_PAID := "warden_timber"
# Blows in quick succession get one answer.
const SHRUG := 0.9
const NO_GATE := 9
# The yard before the gates, and how low a ball has to be to have rolled into it.
const YARD_WIDE := 48.0
const YARD_LOW := 4.0
# The last blow throws its helpers this far off and keeps them down until the river has come.
const CLEARS := 70.0
const CLEAR_FORCE := 46.0
const CLEAR_SECONDS := 4.0
# A ball in the air or a hook that misses the drum by no more than this was meant for it.
const NEAR_MISS := 4.0
const HOOK_MISS := 2.0
# From farther away nobody throws a hook at it in earnest. The rope is shorter: such a throw falls short and still counts.
const HOOK_FAR := 60.0
# From further off, up to here, it is only seen to fall short.
const HOOK_SEEN := 90.0
const HOOK_SPEED := 112.0
# Lower than this over the ground the ball rolls or lands past the drum.
const LEAP := 3.0
# So fast and so straight a leap heads for the drum.
const LEAP_SPEED := 6.0
const LEAP_AIM := 0.5
# A fast ball that comes this close to the drum without touching it sets it ringing, once per pass. A pass is over
# this far off.
const BRUSH := 2.5
const BRUSH_SPEED := 10.0
const PASS_ENDS := 6.0
# Steam that waits for whoever comes in too soon stands this far before the foot of the water.
const FOOT_M := 8.0
# The ear knows that beat by its deeper whistle.
const FOOT_PITCH := 0.75
const VALVE_SHUTS := "relief_valve_shut"
# It would throw the ball out of the yard, onto the ledge above.
const YARD_VENT := "apron_overlook_geyser"

# The winch yields to the rider. Use the combat door for the hit, but
# don't leave a solid kinematic body across the takeoff or the runout.
class GatePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var contact := false
	# A blow landed that the machine does not feel. Shots are no blows.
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
		else:
			# No number, no light and no kick for what costs it nothing.
			result["absorbed"] = true
			result["futile"] = true
		return result

	func apply(result: Dictionary, frame: int) -> void:
		if contact and result.get("shatter", false) and chunks > 0:
			chunks -= 1
			shatter_frame = frame
			contact = false
		else:
			bounced = bounced or result.get("contact", false)


var count := Count.new()
var vent := Vent.new()
var phrase := Phrase.new()
var misses := Miss.new()
var riding := false
var timber := false
var _broken_timbers := 0
# The ball is between the water and the gates, and has not come back to the yard since.
var _beyond := false
var _running := false
var _struck := false
var _entry_speed := 0.0
var _recoil := 0.0
var _reach := 0.0
var _shrugged := SHRUG
var _touching := false
var _leaping := false
# From the drum to the ball a step ago, how near this pass has come, and whether the drum has had its answer in it.
var _from_drum := Vector3.INF
var _nearest := INF
var _answered := false
# Seconds until a hook on its way to the drum is there or at the end of its rope.
var _hook_flies := INF
var _returning := false
# How long the valve has turned.
var _turned := 0.0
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
	# Its line waits for the ball to be past the yard before its own floor.
	w.set_meta("intro_within_m", 96.0)
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.set_meta("warden_hint", "")


func bind_winch(view) -> void:
	_view = view


func figure() -> Array:
	return _view.figure() if is_instance_valid(_view) else []


# The fight begins with a ball on the ground of the yard and the drum before its camera.
func in_sight_of(w, ball: Vector3) -> bool:
	if absf(ball.x - w.home.x) > YARD_WIDE or ball.y - w.terrain.height(ball.x, ball.z) > YARD_LOW:
		return false
	return in_picture(w)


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
static func in_picture(w) -> bool:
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


# Why the last try missed, and how many have been told so far.
func last_miss() -> Dictionary:
	return {"why": misses.why, "told": misses.told}


# From the first lamp that counts until the water has stopped. From behind the water the way leads back, not up the ramp.
func where_clears(w) -> bool:
	return w.hp > 0.0 and count.time >= 0.0 and not _beyond


# Only a rider on the falling water reaches the drum. The water stands still once the last piece is off.
func plate_targets(w) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if riding and w.hp > 0.0:
		out.append({"at": w.family_point_at(), "what": "ram"})
	return out


# Where the player should be: at the foot of the water that comes next or runs now. Null once it carries them, for then
# the drum itself is the mark. From between the water and the gates the way back is to where a run-up begins.
func where_now(w) -> Variant:
	if riding:
		return null
	return run_up(w) if _beyond else foot(w)


# Whether that place can be used now.
func where_open(_w) -> bool:
	return sheet_live() and not _beyond


func run_up(w) -> Vector3:
	var at := foot(w) + Vector3.FORWARD * Count.LAMP_RUN
	at.y = w.terrain.height(at.x, at.z)
	return at


# Two lines, so that the mark does not jump to and fro at one of them.
func _watch_side(w, ball: Vector3) -> void:
	if ball.z > crest(w).z:
		_beyond = true
	elif ball.z < foot(w).z - Count.LAMP_RUN * 0.5:
		_beyond = false


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	var pouring := sheet_live()
	_watch_side(w, ball)
	ctx.root.world.shut_launcher(YARD_VENT, w.hp > 0.0)
	var before := count.lamps()
	var asleep: bool = not ctx.flow.engaged()
	if asleep and not in_picture(w):
		count.rest()
	elif ball.y - w.terrain.height(ball.x, ball.z) <= YARD_LOW:
		# A ball in the air goes for the drum, not for the ramp.
		count.approach(crest(w).z - Count.RUN - ball.z, ball.x - w.home.x, v)
	if asleep and w.hp > 0.0 and ball.distance_to(w.family_point_at()) <= CORE_RADIUS + Tuning.RADIUS:
		w.fleet.combat.strike(w, "ram", v.length() * player.heft(), w.family_point())
	_answer(w, delta, ball)
	_leap(w, ball, v)
	_pass_by(w, ball, v)
	_hook_flies -= delta
	if _hook_flies <= 0.0:
		_hook_flies = INF
		_just_missed(w)
	if asleep or w.hp <= 0.0:
		if _view != null:
			_view.follow(w, self, asleep and w.hp > 0.0, delta)
			if count.lamps() < before:
				_clunk(w)
		return
	if not _running:
		_running = true
		w.fleet.events().grapple_fired.connect(_on_hook.bind(w))
		w.fleet.events().hook_thrown_empty.connect(_on_thrown.bind(w))
		var _heard := _events_of(w).shot_fired.connect(shot.bind(w))
		_log(w, "start")
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
	_clock += delta
	misses.watch(delta, ball - foot(w), v, player.held_heading(), count, _wide(), riding)
	_bank(ball - w.home, Vector3(v.x, 0.0, v.z))
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	# When all three doors open the drum can pay out across the whole
	# rail. Move the machine to meet the rider, keeping contact physical.
	var side := 33.0 if count.jammed else (22.0 if count.phase == 1 else Count.SPAN)
	var target := clampf(ball.x - w.home.x, -33.0, 33.0)
	var across := clampf(target - count.lane * Count.PITCH, -side, side) if riding else 0.0
	_reach = move_toward(_reach, across, (38.0 if count.jammed else 24.0) * delta)
	_pressure(w, delta, ball, v)
	_turned = _turned + delta if valve_turns() else 0.0
	var cycle := count.turns
	if riding:
		count.hold(delta)
	count.advance(delta, ball.x - w.home.x)
	if cycle != count.turns:
		_reset_sheet(w)
	if count.lamps() < before or (cycle != count.turns and count.helped):
		_clunk(w)
	if _view != null:
		_view.follow(w, self, false, delta)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and _clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	var base := foot(w)
	var rel := ball - base
	var wide := _wide()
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
		var bow := 7.0 if (riding or Count.skims(speed)) and v.z > 0.0 else Count.TIMBER_REACH
		if absf(ball.x - log_at.x) < Count.TIMBER_WIDTH * 0.5 and absf(ball.z - log_at.z) < bow and absf(ball.y - log_at.y) < 3.5:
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
	if not riding and not Count.takes(v, player.held_heading()):
		return
	if v.z <= 0.0:
		_leave(w)
		return
	if not riding:
		if rel.z > Count.TAKES_TO or rel.y > Count.RISE:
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
	ctx.run.add_scrap(TIMBER_SCRAP, at)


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
	_leaping = false
	_ask(w, true)


# Whoever goes for the drum where no water stands is shown the way: it flies back against the gate nearest to them,
# and that gate opens next. A blow knocks it there. What only just misses it makes it flinch, with the same end.
func _ask(w, struck: bool) -> void:
	_shrugged = 0.0
	var ctx = w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	var across: float = ball.x - w.home.x
	var cycle := count.turns
	if ctx.flow.engaged():
		misses.went_for_it(count)
	var opens: bool = ctx.flow.engaged() and count.ask(across)
	if cycle != count.turns:
		_reset_sheet(w)
	if _view != null and (struck or opens):
		_view.recoil(ball, struck, Count.nearest(across) if opens else NO_GATE)
	_log(w, ("shrug" if struck else "flinch") + (" opens" if opens else ""))


func _just_missed(w) -> void:
	if w.hp > 0.0 and w.fleet.ctx.flow.engaged() and not riding and not sheet_live() and _recoil <= 0.0 and _shrugged >= SHRUG:
		_ask(w, false)


# A leap counts at its nearest point, once it can no longer become a touch.
func _leap(w, ball: Vector3, v: Vector3) -> void:
	if w.fleet.ctx.player.state.grounded or riding:
		_leaping = false
		return
	var to: Vector3 = w.family_point_at() - ball
	var closing := v.dot(to.normalized())
	if closing >= LEAP_SPEED and closing >= LEAP_AIM * v.length():
		_leaping = true
	elif _leaping and closing <= 0.0:
		_leaping = false
		if to.length() <= CORE_RADIUS + Tuning.RADIUS + NEAR_MISS and ball.y - w.terrain.height(ball.x, ball.z) >= LEAP:
			_just_missed(w)


# With water or without, on the wave or in the air. It costs the machine nothing and the ball nothing.
func _pass_by(w, ball: Vector3, v: Vector3) -> void:
	var before := _from_drum
	_from_drum = ball - w.family_point_at()
	var far := _from_drum.length()
	var touch := CORE_RADIUS + Tuning.RADIUS
	if far > touch + PASS_ENDS or not before.is_finite():
		_nearest = INF
		_answered = false
		return
	_nearest = minf(_nearest, Geometry3D.get_closest_point_to_segment(Vector3.ZERO, before, _from_drum).length())
	_answered = _answered or _nearest <= touch or w.hp <= 0.0 or _recoil > 0.0
	if _answered or far < before.length() or _nearest > touch + BRUSH or v.length() < BRUSH_SPEED:
		return
	# A ball that only rolls past below was not meant for it.
	if not w.fleet.ctx.flow.engaged() or (not riding and ball.y - w.terrain.height(ball.x, ball.z) < LEAP):
		return
	_answered = true
	# A rider's ride is over soon enough, and then it is told.
	if not riding:
		misses.went_for_it(count)
	_log(w, "brush")
	if _view != null:
		_view.brush(ball)


# Where the drum is seen. The picture lowers it into view, so this can be metres away from where it is hit.
func drawn_at(w) -> Vector3:
	return _drum(w)


func _drum(w) -> Vector3:
	return _view.wreck_at() if _view != null else w.family_point_at()


func _on_hook(at: Vector3, w) -> void:
	if not is_instance_valid(w) or w.hp <= 0.0:
		return
	var drum := _drum(w)
	if Geometry3D.get_closest_point_to_segment(drum, w.fleet.ctx.player.shown_position(), at).distance_to(drum) <= CORE_RADIUS + HOOK_MISS:
		_just_missed(w)


# A hook that finds nothing to hold. With the crosshair on the drum it was meant for the drum: it flies there, or as
# far as the rope goes, and the drum answers when it arrives. Thrown from too far it falls short, and nothing answers.
func _on_thrown(w) -> void:
	if not is_instance_valid(w) or w.hp <= 0.0:
		return
	var ctx = w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	var from: Vector3 = ctx.aim_origin()
	var drum := _drum(w)
	var near := Geometry3D.get_closest_point_to_segment(drum, from, from + ctx.aim_forward() * from.distance_to(drum) * 2.0)
	var far := ball.distance_to(drum)
	if near.distance_to(drum) > CORE_RADIUS + HOOK_MISS or far > HOOK_SEEN:
		return
	var on_shell := sqrt(maxf(0.0, CORE_RADIUS * CORE_RADIUS - near.distance_squared_to(drum)))
	var flight := minf(ball.distance_to(near) - on_shell, ctx.player.tuning.f("rope_range"))
	var seconds := flight / HOOK_SPEED
	if far <= HOOK_FAR:
		_hook_flies = seconds
	if _view != null:
		_view.throw_hook(ball + ball.direction_to(near) * flight, seconds)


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
	return foot(w) + Vector3(0, 1.0 + Count.RISE * pow(1.0 - t, 2), Count.RUN * (1.0 - t) - Count.TIMBER_ENDS * t)


func on_chunk_lost(w, left: int) -> void:
	_log(w, "win" if left == 0 else "chunk")
	riding = false
	misses.hit()
	if left == 0:
		_clear_yard(w)
		if _view != null:
			_view.release(w.world_root, w.fleet.ctx.player, w.fleet.events())
		return
	_recoil = 1.0
	if _view != null:
		_tear(w, left)
	count.lose_chunk()
	_reset_sheet(w)


# The rider's own way goes on into the blow, and so does the line they came on: it only looks and sounds harder.
func _tear(boss: Object, left: int) -> void:
	var crew: Object = boss.get("fleet")
	var context: Object = crew.get("ctx")
	var player: Object = context.get("player")
	var ball: Object = player.call("body")
	var all: int = boss.call("chunk_count")
	var velocity: Vector3 = ball.get("linear_velocity")
	var winch: Object = _view
	var root: Object = context.get("root")
	var park: Object = root.get("world") if root != null else null
	var line: float = park.call("line_share") if park != null else 0.0
	winch.call("tear", all - left, velocity, line)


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


# How far to either side of the middle the water takes a ball.
func _wide() -> float:
	return 42.0 if count.jammed else (12.0 if count.phase == 1 else Count.SPAN)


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
	var due := phrase.due(count.phase, count.turns, count.time)
	if due == 0 or vent.cooldown > 0.0 or riding:
		return
	var at := foot(w) + Vector3.FORWARD * FOOT_M if due == Phrase.FOOT else vent.predict(ball, velocity)
	if absf(at.x - w.home.x) > 42.0 or at.z < w.home.z - 90.0 or at.z > w.home.z - 9.0:
		return
	at.y = w.terrain.height(at.x, at.z)
	vent.arm(at)
	if _view != null:
		_view.whistle(at, vent.remaining, FOOT_PITCH if due == Phrase.FOOT else 1.0)
	_log(w, "vent")


# Whether the valve on the drum turns, with its cream target up.
func valve_turns() -> bool:
	return count.phase > 1 and not riding and phrase.calling(count.phase, vent.remaining > 0.0)


# The turning valve and how long it has turned, or an empty dictionary.
func hanging() -> Dictionary:
	if _turned <= 0.0 or _view == null:
		return {}
	var valve: ReliefValve = _view.valve
	return {"at": valve.at(), "age": _turned}


# A shot at the turning valve lets his steam out: what whistles goes, and the water comes sooner and runs longer.
func shot(weapon: String, from: Vector3, to: Vector3, w: Variant) -> void:
	if not is_instance_valid(w) or _view == null or not valve_turns():
		return
	var valve: ReliefValve = _view.valve
	var boss: Object = w
	var health: float = boss.get("hp")
	if health <= 0.0 or not valve.struck(from, to, weapon):
		return
	phrase.hush()
	vent.call_off()
	count.hurry()
	var winch: Object = _view
	winch.call("shut_valve")
	_events_of(boss).world_fact.emit(VALVE_SHUTS, valve.at())
	_log(boss, "valve")


static func _events_of(boss: Object) -> GameEvents:
	var crew: Object = boss.get("fleet")
	var events: GameEvents = crew.call("events")
	return events


# Water and timber push down the yard, steam away from its vent.
static func strike_push(kind: String, away: Vector3) -> Vector3:
	return away * 9.0 + Vector3.UP * 4.0 if kind == "steam" else Vector3(0, 3, -9)


# His own signs, for the recorder of the runs: what is announced just now, and whether it would fall on this ball.
func telegraphs(w: Variant, ball: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if vent.remaining > 0.0:
		out.append({"id": hash(vent.centre), "covers": vent.reaches(ball)})
	var rel := ball - foot(w)
	if count.phase > 1 and count.time > 0.0 and count.time < Count.COUNT:
		out.append({"id": hash(["water", count.turns]), "covers": Count.in_splash(rel)})
	if count.phase == 2 and timber and count.time > 0.0 and count.time < Count.COUNT + TIMBER_TIME:
		out.append({"id": hash(["timber", count.turns]), "covers": in_timber_way(rel)})
	return out


# Whether the timber rolls over this place, seen from the foot of the gate: the way of log_position, as wide as its blow.
static func in_timber_way(rel: Vector3) -> bool:
	var up := clampf((rel.z + 5.0) / (Count.RUN + 5.0), 0.0, 1.0)
	return absf(rel.x) < Count.TIMBER_WIDTH * 0.5 and rel.z > -12.0 and rel.z < Count.RUN + 7.0 and absf(rel.y - 1.0 - Count.RISE * up * up) < 3.5


func _hurt(w, kind: String) -> void:
	var away: Vector3 = w.fleet.ctx.player.shown_position() - vent.centre
	away.y = 0.0
	_source = kind
	if w.deal_big_hit(strike_push(kind, away.normalized())) and kind != "steam":
		_struck = true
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
