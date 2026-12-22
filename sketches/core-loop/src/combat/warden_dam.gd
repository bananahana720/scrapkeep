extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := 1.2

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


var count := Count.new()
var riding := false
var timber := false
var _running := false
var _struck := false
var _entry_speed := 0.0
var _recoil := 0.0
var _reach := 0.0
var _clock := 0.0
var _view
var _trace := OS.has_environment("DAM_TRACE")
var _after: Array[Dictionary] = []
var _source := ""


func install(w) -> void:
	w.replace_posture(GatePosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("plate_name", "Dam Warden")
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
	return _running and count.live()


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
	point.y += _recoil * 11.0
	return point - w.home - (w.family_point_at() - w.global_position)


func plate_reading(_w) -> Dictionary:
	return {"mount": "dam_face"}


func plate_targets(w) -> Array[Dictionary]:
	return [{"at": foot(w), "what": "sheet" if sheet_live() else "sheet_soon"}]


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	if not _running and _view != null:
		_view.pose(w, self)
	if not ctx.flow.engaged() or w.hp <= 0.0:
		return
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	if not _running:
		_running = true
		_log(w, "start")
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
	_clock += delta
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	# The carriage can follow a rider across its gate. The ball keeps its line.
	var across: float = clampf(ball.x - crest(w).x, -5.0, 5.0) if riding else 0.0
	_reach = move_toward(_reach, across, 8.0 * delta)
	var pouring := sheet_live()
	var before := count.lamps()
	var cycle := count.turns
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
	var wide := 42.0 if count.jammed else Count.SPAN
	var speed := Vector2(v.x, v.z).length()
	if absf(rel.x) > wide or rel.z > Count.RUN + 1.0 or rel.z < -18.0:
		_leave(w)
		return
	# The first ripple reaches a running ball before the falling lip.
	# No steering force. A crosswise roll stays crosswise.
	if rel.z < 0.0 and count.time > 1.0 and speed > 8.0 and v.z > 5.0 and speed < 19.0:
		player.add_external_accel(Vector3(v.x, 0, v.z).normalized() * 38.0)
	if not sheet_live():
		return
	# The breaking wave hits once, where the dashed ring was. The water
	# behind it is the ride, not a lingering floor attack.
	if not pouring and Count.in_splash(rel):
		_hurt(w, "water")
	if count.phase == 2 and timber and count.time < Count.COUNT + TIMBER_TIME:
		var log_at := log_position(w)
		if absf(ball.x - log_at.x) < 8.0 and absf(ball.z - log_at.z) < 2.0 and absf(ball.y - log_at.y) < 2.7:
			timber = false
			if riding or Count.skims(speed):
				ctx.run.add_scrap(12, ball)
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
	_recoil = 1.0
	count.lose_chunk()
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


func _hurt(w, kind: String) -> void:
	_struck = true
	_source = kind
	var shove := Vector3(0, 3, -9)
	if w.has_method("deal_big_hit"):
		w.deal_big_hit(shove, 1.0)
	else:
		# Remove this compatibility path when the shared hit rule lands.
		var v: Vector3 = w.fleet.ctx.player.planar_velocity()
		if v.length() > 6.0:
			shove = v.normalized() * maxf(0.0, shove.dot(v.normalized()))
		w.hit_player.emit(0.20 * w.fleet.ctx.run.max_hp, shove)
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
