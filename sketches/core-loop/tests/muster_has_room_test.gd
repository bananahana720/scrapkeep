extends SceneTree
# Stocktake muster pre-siren room check across 60 / 90 / 120 Hz:
# - First tick inside call_m asks at once; repeated bad-ground checks stay <= 5/s.
# - No siren begins when the ball is on ground that cannot hold the ring.
# - No siren begins when the ball is on clear ground now but projected 6 s travel hits bad ground.
# - When both now and projected 6 s ground are clear, the siren begins once and lands a live ring.
# - In a park with a net over open sky, land under the net is no room: whatever comes down there is lost.
# No bypass flags exist here or in activities.gd; planted faults patch activities.gd externally.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const EXPECTED_CHECKS := 18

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


func _fresh_stage(game, called_seed: int):
	game.run.run_seed = called_seed
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.run.set_max_hp(99999.0)
	for _i in 4:
		await physics_frame
	return _find_muster(game)


func _run_at_hz(hz: int) -> bool:
	Engine.physics_ticks_per_second = hz
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	# Do NOT set ctx.calm = true: activities.gd:943 calls no survival site while calm is on.
	# Match stocktake_muster_test.gd by using Scripted intent and high max HP.
	game.flow.force_warden = false
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.ctx.tuning.set_option("stocktake", "on")
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for _i in 4:
		await physics_frame
	var map = game.ctx.terrain.map()
	var called_seed := -1
	for seed in 60:
		game.run.run_seed = seed
		if not game.world.activities.survival_spec(map, "stocktake_muster").is_empty():
			called_seed = seed
			break
	if called_seed < 0:
		_t.check("%d Hz called seed found" % hz, false, "no seed in 0..59 called stocktake_muster")
		game.free()
		await physics_frame
		return false
	var announced := []
	game.events.event_announced.connect(func(id: String, sec: float, _at: Vector3):
		if id == "stocktake_muster":
			announced.append(sec))

	# 1-3: fresh stage, bad ground asks at once, stays <= 5/s, and never calls a siren.
	var s = await _fresh_stage(game, called_seed)
	if s == null:
		_t.check("%d Hz muster present" % hz, false, "seed %d built no muster" % called_seed)
		game.free()
		await physics_frame
		return false
	var bad := _pick_spot(game, s, false)
	if bad == Vector2.INF:
		_t.check("%d Hz bad spot found" % hz, false, "none inside call_m")
	else:
		var checks_before: int = s.yard_checks
		await _hold_at(game, bad, Vector3.ZERO, 1)
		var first_tick_asked: int = s.yard_checks - checks_before
		_t.check("%d Hz: first tick inside call_m asks at once" % hz,
			first_tick_asked == 1, "asked=%d" % first_tick_asked)
		await _hold_at(game, bad, Vector3.ZERO, 2 * hz - 1)
		var total_checks: int = s.yard_checks - checks_before
		_t.check("%d Hz: bad-ground checks stay at or under 5 per second" % hz,
			total_checks <= 10, "checks=%d in 2.0 s (max 10)" % total_checks)
		_t.check("%d Hz: no siren begins on bad ground or heading into bad ground" % hz,
			not s.yard_called and announced.is_empty(),
			"bad=%s called=%s announced=%s" % [str(bad), str(s.yard_called), str(announced)])

	# 4: fresh stage (so a planted call in 1-3 cannot leak into 4), clear now + bad in 6 s -> no siren.
	announced.clear()
	s = await _fresh_stage(game, called_seed)
	var into_bad := _pick_heading_into_bad(game, s) if s != null else {}
	if into_bad.is_empty():
		_t.check("%d Hz heading-into-bad spot found" % hz, false, "none inside call_m")
	else:
		await _hold_at(game, into_bad["at"], into_bad["vel"], int(ceil(0.6 * hz)))
		_t.check("%d Hz: no siren begins when 6 s projection enters bad ground" % hz,
			not s.yard_called and announced.is_empty(),
			"at=%s vel=%s called=%s announced=%s" % [str(into_bad["at"]), str(into_bad["vel"]), str(s.yard_called), str(announced)])

	# 5: fresh stage (so a planted call in 4 cannot leak into 5), clear now and projected -> siren + ring.
	announced.clear()
	s = await _fresh_stage(game, called_seed)
	var safe := _pick_safe_pair(game, s) if s != null else {}
	if safe.is_empty():
		_t.check("%d Hz safe landing pair found" % hz, false, "none inside call_m")
	else:
		var wait_ticks := int(ceil((float(safe["siren_s"]) + 0.5) * hz))
		await _hold_at(game, safe["at"], safe["vel"], wait_ticks)
		_t.check("%d Hz: siren begins on clear ground and ends in a landed ring" % hz,
			announced.size() == 1 and s.started and s.visible,
			"announced=%s started=%s visible=%s" % [str(announced), str(s.started), str(s.visible)])

	# 6: the park with open sky.
	game.flow.enter_stage(6, Vector3.ZERO, false)
	for _i in 4:
		await physics_frame
	var net: float = game.ctx.terrain.map().sky_below()
	var under := 0
	var roomy := []
	for x in range(-400, 401, 20):
		for z in range(-600, 401, 20):
			if game.ctx.terrain.height(x, z) < net:
				under += 1
				if game.world.activities.clear_ground(PackedVector2Array([Vector2(x, z)]), 24.0):
					roomy.append(Vector2(x, z))
	_t.check("%d Hz: land under the net has no room for a ring" % hz, net > -INF and under > 100 and roomy.is_empty(),
		"%d places under it, %d with room" % [under, roomy.size()])

	game.free()
	await physics_frame
	return true


func _run() -> void:
	var old_hz := Engine.physics_ticks_per_second
	for hz in RATES:
		if not await _run_at_hz(hz):
			Engine.physics_ticks_per_second = old_hz
			quit(_t.verdict())
			return
	Engine.physics_ticks_per_second = old_hz
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	_t.eq("no skipped checks", _t.skips, 0)
	quit(_t.verdict())
