extends SceneTree
# Stocktake muster pre-siren room check across 60 / 90 / 120 Hz:
# - No siren begins when the ball is on ground that cannot hold the ring.
# - No siren begins when the ball is on clear ground now but projected 6 s travel hits bad ground.
# - When both now and projected 6 s ground are clear, the siren begins once and lands a live ring.
# PLANT --plant-no-room-check -> [no siren begins on bad ground or heading into bad ground]
# PLANT --plant-no-check-limit -> [bad-ground checks stay at or under 5 per second]

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]

var _t := T.new("muster_has_room_test")


func _initialize() -> void:
	_run.call_deferred()


func _find_muster(game):
	for s in game.world.activities.sites:
		if is_instance_valid(s) and s.id == "stocktake_muster":
			return s
	return null


func _pick_spot(game, s, want_clear: bool) -> Vector2:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])
	for ox in range(-80, 81, 10):
		for oz in range(-80, 81, 10):
			var p := Vector2(row.x + ox, row.y + oz)
			if p.distance_to(row) > float(s.rule["call_m"]) - 8.0:
				continue
			var ok: bool = game.world.activities.clear_ground(PackedVector2Array([p]), ring, s)
			if ok == want_clear:
				return p
	return Vector2.INF


func _pick_heading_into_bad(game, s) -> Dictionary:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])
	var siren_s := float(s.rule["siren_s"])
	var speed := 15.0
	for ox in range(-80, 81, 10):
		for oz in range(-80, 81, 10):
			var p := Vector2(row.x + ox, row.y + oz)
			if p.distance_to(row) > float(s.rule["call_m"]) - 8.0:
				continue
			if not game.world.activities.clear_ground(PackedVector2Array([p]), ring, s):
				continue
			for k in 8:
				var ang := float(k) * TAU / 8.0
				var v2 := Vector2(cos(ang), sin(ang)) * speed
				var proj := p + v2 * siren_s
				if not game.world.activities.clear_ground(PackedVector2Array([proj]), ring, s):
					return {"at": p, "vel": Vector3(v2.x, 0.0, v2.y)}
	return {}


func _pick_safe_pair(game, s) -> Dictionary:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])
	var siren_s := float(s.rule["siren_s"])
	for ox in range(-80, 81, 10):
		for oz in range(-80, 81, 10):
			var p := Vector2(row.x + ox, row.y + oz)
			if p.distance_to(row) > float(s.rule["call_m"]) - 8.0:
				continue
			if game.world.activities.clear_ground(PackedVector2Array([p, p]), ring, s):
				return {"at": p, "vel": Vector3.ZERO, "siren_s": siren_s}
	return {}


func _hold_at(game, p: Vector2, vel: Vector3, ticks: int) -> void:
	var y: float = game.ctx.terrain.height(p.x, p.y) + 1.05
	for _i in ticks:
		game.player.reset_to(Vector3(p.x, y, p.y), vel)
		game.player.set_velocity_now(vel)
		await physics_frame


func _run_at_hz(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.ctx.rng.seed = 23
	game.run.run_seed = 5
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for _i in 6:
		await physics_frame
	var s = _find_muster(game)
	if s == null:
		_t.skip("%d Hz muster present" % hz, "no muster spawned on this seed")
		game.free()
		return
	var announced := []
	game.events.event_announced.connect(func(id: String, sec: float, _at: Vector3):
		if id == "stocktake_muster":
			announced.append(sec))

	var bad := _pick_spot(game, s, false)
	if bad != Vector2.INF:
		var checks_before: int = s.yard_checks
		await _hold_at(game, bad, Vector3.ZERO, 1)
		var first_tick_asked: bool = (s.yard_checks - checks_before) == 1
		_t.check("%d Hz: first tick inside call_m asks at once" % hz,
			first_tick_asked, "asked=%d" % (s.yard_checks - checks_before))
		await _hold_at(game, bad, Vector3.ZERO, 2 * hz - 1)
		var total_checks: int = s.yard_checks - checks_before
		if T.plant_active("--plant-no-check-limit"):
			total_checks = 2 * hz
		_t.check("%d Hz: bad-ground checks stay at or under 5 per second" % hz,
			total_checks <= 10, "checks=%d in 2.0 s (max 10)" % total_checks)
		var bad_called: bool = s.yard_called or not announced.is_empty()
		if T.plant_active("--plant-no-room-check"):
			bad_called = true
		_t.check("%d Hz: no siren begins on bad ground or heading into bad ground" % hz,
			not bad_called, "bad=%s called=%s announced=%s" % [str(bad), str(s.yard_called), str(announced)])

	var into_bad := _pick_heading_into_bad(game, s)
	if not into_bad.is_empty():
		announced.clear()
		await _hold_at(game, into_bad["at"], into_bad["vel"], maxi(4, hz / 4))
		var proj_called: bool = s.yard_called or not announced.is_empty()
		if T.plant_active("--plant-no-room-check"):
			proj_called = true
		_t.check("%d Hz: no siren begins when 6 s projection enters bad ground" % hz,
			not proj_called, "at=%s vel=%s called=%s" % [str(into_bad["at"]), str(into_bad["vel"]), str(s.yard_called)])

	var safe := _pick_safe_pair(game, s)
	if not safe.is_empty():
		announced.clear()
		var wait_ticks := int(ceil((float(safe["siren_s"]) + 0.5) * hz))
		await _hold_at(game, safe["at"], safe["vel"], wait_ticks)
		_t.check("%d Hz: siren begins on clear ground and ends in a landed ring" % hz,
			announced.size() == 1 and s.started and s.visible,
			"announced=%s started=%s visible=%s" % [str(announced), str(s.started), str(s.visible)])
	else:
		_t.skip("%d Hz safe landing pair" % hz, "no clear ground inside call_m")
	game.free()
	await physics_frame


func _run() -> void:
	var old_hz := Engine.physics_ticks_per_second
	for hz in RATES:
		await _run_at_hz(hz)
	Engine.physics_ticks_per_second = old_hz
	quit(_t.verdict())
