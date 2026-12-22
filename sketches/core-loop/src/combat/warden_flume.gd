extends RefCounted

const Swing := preload("res://src/combat/flume_swing.gd")
const REST_REACH := 5.4
const OFFER_REACH := 7.0
const SLEW := 3.0
const Pressure := preload("res://src/combat/flume_pressure.gd")

# One volley cracks a chunk. A later volley or a pass through the eye
# finishes it. Reuse the posture crack so the plate shows the half hit.
class PumpPosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var passing := false
	var fired_on := -1

	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		result.merge({"gain": 0.0, "shatter": false, "crack": false, "dealt": 0.0, "take": 1}, true)
		if not staggered or chunks <= 0 or hit.circuit:
			return result
		var shot: bool = not result.contact and hit.punch > 0 and fired_on != staggers
		if passing or (shot and cracked):
			result.merge({"shatter": true, "part": hit.point, "full": true, "glance": false,
					"dealt": maxf(0.0, float(hit.hp) - float(hit.max_hp) * (chunks - 1) / 3.0)}, true)
		elif shot:
			result.merge({"crack": true, "part": hit.point, "full": true, "glance": false,
					"dealt": float(hit.max_hp) / 6.0}, true)
		return result

	func apply(result: Dictionary, frame: int) -> void:
		if not staggered and not result.get("lift", false):
			return
		if result.get("crack", false):
			fired_on = staggers
		super.apply(result, frame)


var swing := Swing.new()
var pressure := Pressure.new()
var clock := 0.0
var _view
var _released := false
var arm_yaw := PI
var _arm_time := 0.0
var _lift_left := 0.0
var _bank_reach := true
var _returning := false
var _trace := OS.has_environment("PUMP_TRACE")
var _source := ""
var _after: Array[Dictionary] = []


func install(w) -> void:
	pressure.origin = w.terrain.drop_point(w.home.x, w.home.z, 0.0)
	w.replace_posture(PumpPosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("warden_hint", "")
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.fit_camera_shell()
	if w.fleet != null and is_instance_valid(w.fleet.ctx.camera):
		w.fleet.ctx.camera.frame_above_ball(w)


func bind_pump(view) -> void:
	_view = view


func line_fuse() -> Swing:
	return swing


func arm_extension() -> float:
	return (OFFER_REACH - REST_REACH) * sin(PI * swing.help_left / 2.0)


func grip_point() -> Vector3:
	var height := 6.0 + swing.answer_height() + swing.lift * 4.0 - sin(PI * swing.help_left / 2.0) * 2.5
	var reach := Vector3.RIGHT.rotated(Vector3.UP, arm_yaw) * (REST_REACH + arm_extension())
	return pressure.origin + reach + Vector3.UP * height


func core_point() -> Vector3:
	return pressure.origin + Vector3.UP * 2.4


func mount_offset(w, time: float) -> Vector3:
	# Slew the real pin around the rack. Neither the renderer nor the
	# camera decides where a line attaches, even on a headless run.
	var dt := maxf(0.0, time - _arm_time)
	_arm_time = time
	if is_instance_valid(w.target):
		var to: Vector3 = w.target.shown_position() - pressure.origin
		if Vector2(to.x, to.z).length() > 3.0:
			arm_yaw = rotate_toward(arm_yaw, atan2(-to.z, to.x), SLEW * dt)
	return (core_point() if w.staggered() else grip_point()) - w.home


func _line_state(state: String, target, _at: Vector3, _cause: String, w) -> void:
	if state == "let_go" and target == w:
		_released = true


func step(w, dt: float) -> void:
	var ctx = w.fleet.ctx
	if is_instance_valid(_view):
		_view.pose(w, self)
	if not ctx.flow.engaged() or w.hp <= 0.0:
		return
	if clock == 0.0:
		ctx.flow.beacon.retire_ring()
		pressure.approach(ctx.player.shown_position(), ctx.player.planar_velocity())
		ctx.events.line_state_changed.connect(_line_state.bind(w))
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
		_log(w, "start")
	clock += dt
	var pilot = ctx.player
	var ball: Vector3 = pilot.shown_position()
	var v: Vector3 = pilot.planar_velocity()
	var rel := ball - pressure.origin
	var offset := Vector2(rel.x, rel.z)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	_water(w, dt, ball, v, offset.length())
	if w.staggered():
		if ball.distance_to(core_point()) <= 5.0 and v.length() >= 14.0:
			var posture: PumpPosture = w.posture_model()
			posture.passing = true
			w.fleet.combat.strike(w, "ram", v.length() * pilot.heft(), w.family_point())
			posture.passing = false
		return
	var attached := _line_on(w)
	if not swing.hooked and swing.return_left > 0.0 and attached:
		pilot.cut_line("out_of_reach")
		attached = false
	if swing.phase == 3 and not swing.hooked:
		_bank_reach = offset.length() >= (Swing.TROUGH if _bank_reach else Swing.TROUGH + 1.0)
		if attached and not _bank_reach:
			pilot.cut_line("out_of_reach")
			attached = false
	if attached and not swing.hooked:
		_log(w, "hook")
	var gap: float = pilot.kit.rope - ball.distance_to(grip_point())
	var returning := swing.return_left > 0.0
	var letting_go := _released
	var beat := swing.step(dt, offset, Vector2(v.x, v.z), attached, gap, _released)
	_released = false
	if returning and swing.return_left <= 0.0:
		w.set_harpoon_anchor(true)
		_cue(w, "offer")
	match beat:
		Swing.Beat.HELPING:
			_cue(w, "offer")
		Swing.Beat.RAM:
			_cue(w, "ram")
		Swing.Beat.OPEN:
			_cue(w, "release" if letting_go else "ram")
			w.posture_model().stagger_seconds = swing.open_seconds() if letting_go else 3.0
			w.apply_posture_hit({"gain": 100.0, "lift": true})
			if not w.staggered():
				swing.lift = 0.0
		Swing.Beat.EARLY:
			_cue(w, "early")
		Swing.Beat.VENT:
			pilot.cut_line("vent")
			if swing.return_left > 0.0:
				w.set_harpoon_anchor(false)
			_cue(w, "vent")
			_hurt(w, "vent", rel.normalized())


func _water(w, dt: float, ball: Vector3, v: Vector3, radius: float) -> void:
	var pilot = w.fleet.ctx.player
	var before := pressure.warning
	var spray := pressure.spray
	var hit := pressure.step_strike(dt, swing.phase, ball, v, swing.hooked)
	if before > 0.0 and pressure.warning == 0.0 and pressure.spray > spray:
		w.fleet.events().mark_struck.emit("flume_stamp" if pressure.stamp else "flume_jet")
	if hit:
		if pressure.stamp:
			_hurt(w, "stamp", Vector3.ZERO)
		else:
			_hurt(w, "jet", pressure.heading)
	if before == 0.0 and pressure.warning > 0.0:
		_cue(w, "stamp" if pressure.stamp else "jet")
		w.fleet.events().mark_laid.emit("flume_stamp" if pressure.stamp else "flume_jet", pressure.mark())
	if pressure.stamp and spray <= 0.0 and pressure.spray > 0.0:
		_cue(w, "burst")
	var warning: bool = pressure.surge != null and pressure.surge.elapsed == 0.0
	var wash := pressure.step_surge(dt, ball, v)
	if warning:
		if swing.return_left < Swing.CREST:
			swing.catch_crest()
		_cue(w, "rise")
	match wash:
		Pressure.Wash.LOW:
			var out := ball - pressure.origin
			out.y = 0.0
			_hurt(w, "flood", out.normalized())
		Pressure.Wash.HIGH:
			swing.catch_crest()
			_cue(w, "ride")
			_lift_left = 0.36
	# Water fills the inner track after each break. Leave a crossing
	# through the middle for a released shot or a run in from the wall.
	if radius >= Pressure.WALL and radius <= Swing.RIM:
		_returning = true
	elif radius < Swing.BANK or radius > Swing.RIM:
		_returning = false
	if _returning and swing.phase >= 2:
		var inward := pressure.origin - ball
		inward.y = 0.0
		# Up the high bank and back in, never pull against an outgoing roll.
		if v.dot(inward) > 0.0 and v.length() < 22.0:
			pilot.add_external_accel(v.normalized() * 12.0)
	var rise := 0.0
	if _lift_left > 0.0:
		_lift_left -= dt
		rise = 56.0
		var to_core := pressure.origin - ball
		to_core.y = 0.0
		if v.dot(to_core) >= 0.0:
			pilot.add_external_accel(to_core.normalized() * 20.0)
	elif swing.phase == 3 and radius >= Pressure.WALL and radius <= Swing.RIM and v.length() >= 8.0:
		var y: float = ball.y - pressure.origin.y
		rise = clampf((4.0 - y) * 20.0 - pilot.body().linear_velocity.y * 6.0 + pilot.tuning.f("gravity"), 0.0, 78.0)
	if rise > 0.0:
		pilot.add_external_accel(Vector3.UP * rise)


static func strike_push(kind: String, dir: Vector3) -> Vector3:
	match kind:
		"stamp":
			return Vector3.UP * 7.0
		"flood":
			return dir * 8.0 + Vector3.UP * 4.0
	return dir * 9.0 + Vector3.UP * 3.0


func _hurt(w, kind: String, dir: Vector3) -> void:
	_source = kind
	w.blow_name = "flume_" + kind
	w.deal_big_hit(strike_push(kind, dir))
	w.blow_name = ""
	_source = ""


func on_stagger(w, opened: bool) -> void:
	if opened:
		_cue(w, "open")
		if _trace:
			print("OPEN %.3f %d %.3f" % [clock, swing.phase, w.stagger_left()])
	else:
		swing.lift = 0.45


func on_chunk_lost(w, left: int) -> void:
	if w.posture_model().passing:
		_cue(w, "pass")
	if left == 0 and _trace:
		var tick: SceneTreeTimer = w.get_tree().create_timer(0.12, false, true)
		tick.timeout.connect(_exit_speed.bind(w.fleet.ctx.player), CONNECT_ONE_SHOT)
	_cue(w, "win" if left == 0 else "chunk")
	var activities = w.fleet.ctx.root.world.activities
	activities.drop_next_span()
	if _view != null:
		_view.break_span(swing.phase, w.world_root)
	if left > 0:
		swing.advance()
		w.set_harpoon_anchor(false)
		pressure.change(activities.pump_loop(pressure.origin) if swing.phase == 3 else null)


static func _exit_speed(pilot) -> void:
	if is_instance_valid(pilot) and pilot.is_inside_tree():
		print("EXIT_SPEED %.2f" % pilot.planar_velocity().length())


func on_exit(w) -> void:
	if clock > 0.0 and is_instance_valid(w.fleet):
		var events = w.fleet.events()
		events.line_state_changed.disconnect(_line_state.bind(w))
		if _trace:
			events.player_hit.disconnect(_record_hit.bind(w))


func _cue(w, event: String) -> void:
	_log(w, event)
	if _trace and event in ["ride", "ram", "release", "early", "vent", "chunk", "pass"]:
		_after.append({"event": "after_" + event, "at": clock + 0.12})
	if _view != null:
		_view.cue(event, self)


func _record_hit(amount: float, source: String, w) -> void:
	var event := "hit_%s_%.2f" % [_source if _source else source.replace(" ", "-"), amount]
	_log(w, event)
	_after.append({"event": "after_" + event, "at": clock + 0.12})


func _log(w, event: String) -> void:
	if not _trace:
		return
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var v: Vector3 = w.fleet.ctx.player.body().linear_velocity
	var run = w.fleet.ctx.run
	print("PUMP %d %.3f %d %s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %d %.3f %.2f" % [
		Engine.get_process_frames(), clock, swing.phase, event, run.hp, Vector2(v.x, v.z).length(),
		ball.x, ball.y, ball.z, v.x, v.y, v.z, int(swing.taut), swing.heat, run.max_hp])


static func _is_flume(warden) -> bool:
	return warden.spec.get("park_landmark", false) and warden.family == "reactor" and warden.mounting == "flume"


func plate_reading(warden) -> Dictionary:
	if _is_flume(warden):
		return {"mount": "flume"}
	return {}


func plate_targets(warden) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _is_flume(warden):
		var outward: Vector3 = warden.target.shown_position() - pressure.origin
		outward.y = 0.0
		if swing.phase == 2 and swing.return_left > 0.0 and not warden.staggered():
			var next := outward.normalized().rotated(Vector3.UP, -swing.turn * 0.8)
			out.append({"at": pressure.origin + next * Pressure.WALL, "what": "bank"})
			return out
		if swing.phase == 3 and (not _bank_reach or swing.return_left > 0.0) and not warden.staggered() and not swing.hooked:
			out.append({"at": pressure.origin + outward.normalized() * Pressure.WALL, "what": "bank"})
			return out
		var what := "core" if warden.staggered() else "shoot" if _line_on(warden) else "latch"
		out.append({"at": warden.global_position, "what": what})
	return out


func _line_on(warden) -> bool:
	var target = warden.target
	var kit = target.get("kit") if target != null else null
	return kit != null and kit.hooked and kit.on_body and kit.anchor_body == warden
