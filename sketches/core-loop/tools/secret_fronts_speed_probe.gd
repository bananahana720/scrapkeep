extends SceneTree

# Measures real ball speed 0.1 s before and 0.3 s after breaking through a SecretFront
# by driving straight at the front with Intent.Scripted (no direct velocity writes, L38 clean).
# Checks 16 and 24 m/s approaches, light and heavy balls; asserts speed loss <= 2.0 m/s.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Secrets := preload("res://src/core/secrets.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")

const CASES := [
	["brick_infill_16_light", "dam_turbine_hall", 16.0, false],
	["steel_window_24_light", "dam_shift_radio", 24.0, false],
	["steel_shutter_16_heavy", "spillway_dam_vault", 16.0, true],
	["valve_door_24_heavy", "timed_door", 24.0, true],
]

var _g


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	StageLocks.active = false
	seed(11)
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	await process_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for _i in 20:
		await physics_frame
	_g.run.set_max_hp(999.0)
	_g.run.hp = 999.0
	if _g.ctx != null and _g.ctx.profile != null:
		Secrets.note_rout(_g.ctx.profile, "brindle", 300.0)
		Secrets.roll_door(_g.ctx.profile)
	_g.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 300:
		await physics_frame
		if i > 60 and _g.world != null and _g.world.activities != null:
			break
	for _i in 25:
		await physics_frame

	var dt := 1.0 / maxf(float(Engine.physics_ticks_per_second), 30.0)
	var before_ticks := maxi(1, int(round(0.1 / dt)))
	var after_ticks := maxi(1, int(round(0.3 / dt)))
	var all_ok := true
	var acts = _g.world.activities

	for c: Array in CASES:
		var label := String(c[0])
		var row_id := String(c[1])
		var want_v := float(c[2])
		var heavy := bool(c[3])
		var site = _find_site(acts, row_id)
		if site == null:
			print("SPEED_PROBE %s missing site=%s" % [label, row_id])
			all_ok = false
			continue
		if site.done:
			print("SPEED_PROBE %s already done" % label)
			all_ok = false
			continue
		var fwd: Vector3 = site.global_basis.z.normalized()
		var runup := 26.0 if want_v > 20.0 else 18.0
		var start_pos: Vector3 = site.global_position + fwd * runup
		start_pos.y = float(_g.ctx.terrain.height(start_pos.x, start_pos.z)) + 1.4
		var old_mass_of: Callable = _g.player.mass_of
		_g.player.mass_of = func() -> float: return 2.5 if heavy else 0.0
		_g.player.reset_to(start_pos)
		_g.camera.yaw = atan2(fwd.x, fwd.z)

		var history: Array[float] = []
		var broke_tick := -1
		var after_v := -1.0
		for tick in 360:
			_g.run.hp = 999.0
			var spd: float = _g.player.state.velocity.length()
			var to: Vector3 = site.global_position - _g.player.shown_position()
			_g.camera.yaw = atan2(-to.x, -to.z)
			_g.player.source.hold = {"move": Vector2(0.0, 1.0), "boost_held": spd < want_v + 1.0}
			await physics_frame
			spd = _g.player.state.velocity.length()
			history.append(spd)
			if broke_tick < 0 and site.done:
				broke_tick = tick
			if broke_tick >= 0 and tick == broke_tick + after_ticks:
				after_v = spd
				break
		_g.player.source.hold = {}
		_g.player.mass_of = old_mass_of
		var before_idx := maxi(0, broke_tick - before_ticks)
		var before_v := history[before_idx] if broke_tick >= 0 and before_idx < history.size() else -1.0
		var loss := before_v - after_v if before_v >= 0.0 and after_v >= 0.0 else 99.0
		var ok := broke_tick >= 0 and loss <= 2.0
		all_ok = all_ok and ok
		print("SPEED_PROBE %s target=%.0f before=%.2f after=%.2f loss=%.2f ok=%s" % [label, want_v, before_v, after_v, loss, str(ok)])

	print("SPEED_PROBE_DONE ok=%s" % str(all_ok))
	quit(0 if all_ok else 1)


func _find_site(acts, row_id: String):
	for s in acts.sites:
		if is_instance_valid(s) and String(s.row_id) == row_id:
			return s
	return null
