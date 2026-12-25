extends SceneTree
# The way of a travelling ring is worked out before the ring lands, across 60 / 90 / 120 Hz:
# - Asked a few points at a time, a route chooses the way SurvivalCount.begin() chooses, and never asks for more
#   points at once than it was given.
# - For a ball that rolls straight, the way is ready before the ring lands, and it is the way for that place.
# - A ball that is suddenly elsewhere when the siren ends still gets its ring within MUSTER_DUE_S, where it is now.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const MusterRoute := preload("res://src/world/muster_route.gd")
const SurvivalCount := preload("res://src/world/survival_count.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEED := 14.0
const POINTS := 4
const EXPECTED_CHECKS := 12

var _t := T.new("muster_route_test")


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


func _hold_at(game, p: Vector2, vel: Vector3, ticks: int, up := 0.0) -> void:
	var y: float = game.ctx.terrain.height(p.x, p.y) + 1.05 + up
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


# Holds the ball on `spot` until `left` ticks before the siren ends.
func _until_siren_ends(game, s, spot: Vector2, left: int) -> void:
	var hz := Engine.physics_ticks_per_second
	for tick in 8 * hz:
		if s.yard_called and s.yard_siren <= float(left) / hz:
			return
		await _hold_at(game, spot, Vector3.ZERO, 1)


# Free ground a jump from `spot` and as high, so that only the distance tells the two apart.
func _pick_elsewhere(game, s, spot: Vector2) -> Vector2:
	for off in range(40, 200, 10):
		for k in 16:
			var p := spot + Vector2.from_angle(TAU * k / 16.0) * off
			if absf(game.ctx.terrain.height(p.x, p.y) - game.ctx.terrain.height(spot.x, spot.y)) < 4.0 \
					and game.world.activities.clear_ground(PackedVector2Array([p]), float(s.rule["ring"]), s):
				return p
	return Vector2.INF


func _begun(game, s, at: Vector2, heading: Vector2) -> float:
	var count := SurvivalCount.new(1, "muster")
	count.begin(at, heading, func(lap: PackedVector2Array) -> bool: return game.world.activities.clear_ground(lap, float(s.rule["ring"]), s))
	return count.way


# A place with a free circle, also a metre before and after it, for a ball that rolls to it along a second of free ground.
func _pick_ride(game, s) -> Dictionary:
	var row := Vector2(s.global_position.x, s.global_position.z)
	for ox in range(-300, 301, 20):
		for oz in range(-300, 301, 20):
			for k in 8:
				var way := Vector2.from_angle(TAU * k / 8.0)
				var line := PackedVector2Array()
				for back in range(0, 16, 3):
					line.append(row + Vector2(ox, oz) - way * back)
				if game.world.activities.clear_ground(line, float(s.rule["ring"]), s) and [0.0, -1.0, 1.0].all(
						func(off: float) -> bool: return _begun(game, s, line[0] + way * off, way) != 0.0):
					return {"at": line[0], "way": way}
	return {}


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
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.tuning.set_option("stocktake", "on")
	var called_seed := -1
	for sd in 40:
		game.run.run_seed = sd
		if not game.world.activities.survival_spec(game.ctx.terrain.map_for(2), "stocktake_muster").is_empty():
			called_seed = sd
			break
	var s = await _fresh_stage(game, called_seed)
	if s == null:
		_t.check("[%d Hz] the flume has its muster" % hz, false, "no site")
		return false
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])

	var same := true
	var most := [0]
	var tried := {"circle": 0, "still": 0}
	var fits := func(points: PackedVector2Array) -> bool:
		most[0] = maxi(most[0], points.size())
		return game.world.activities.clear_ground(points, ring, s)
	for ox in range(-240, 241, 60):
		for oz in range(-240, 241, 60):
			var at := row + Vector2(ox, oz)
			if not game.world.activities.clear_ground(PackedVector2Array([at]), ring, s):
				continue
			var heading := Vector2.from_angle(ox + oz * 0.7)
			var route := MusterRoute.new("muster", at, heading)
			for _i in 200:
				route.step(POINTS, fits)
			same = same and route.done and route.way == _begun(game, s, at, heading)
			tried["still" if route.way == 0.0 else "circle"] += 1
	_t.check("[%d Hz] a route asked a few points at a time chooses the way begin() chooses" % hz, same and tried["circle"] > 0 and tried["still"] > 0, "%s" % tried)
	_t.check("[%d Hz] it never asks for more points at once than it was given" % hz, most[0] == POINTS, "at most %d" % most[0])

	# Looked for once the siren sounds: other sites may still open or close before that, and they take up ground.
	var spot := _pick_spot(game, s, true)
	await _until_siren_ends(game, s, spot, hz)
	var ride := _pick_ride(game, s)
	if ride.is_empty():
		_t.check("[%d Hz] a free ride is found" % hz, false)
		return false
	var velocity := Vector3(ride["way"].x, 0.0, ride["way"].y) * SPEED
	var ready := false
	for tick in range(hz, -hz, -1):
		if s.started:
			break
		ready = s.yard_route != null and s.yard_route.done
		await _hold_at(game, ride["at"] - ride["way"] * SPEED * tick / hz, velocity, 1)
	var ball: Vector3 = game.player.shown_position()
	var landed := Vector2(s.global_position.x, s.global_position.z)
	_t.check("[%d Hz] for a ball that rolls straight the way is ready before the ring lands, and it is that place's way" % hz,
		s.started and ready and s.yard.way != 0.0 and s.yard.way == _begun(game, s, landed, ride["way"]) and landed.distance_to(Vector2(ball.x, ball.z)) < 1.5,
		"started %s ready %s way %.0f, begin() %.0f, %.1f m from the ball" % [s.started, ready, s.yard.way, _begun(game, s, landed, ride["way"]), landed.distance_to(Vector2(ball.x, ball.z))])

	s = await _fresh_stage(game, called_seed)
	await _until_siren_ends(game, s, spot, 1)
	var planned: bool = s.yard_route != null
	var elsewhere := _pick_elsewhere(game, s, spot)
	var late := 0
	while not s.started and late < hz:
		await _hold_at(game, elsewhere, velocity, 1)
		late += 1
	landed = Vector2(s.global_position.x, s.global_position.z)
	_t.check("[%d Hz] a ball that is suddenly elsewhere gets its ring a quarter second later at most, where it is now" % hz,
		planned and s.started and late <= int(game.world.activities.MUSTER_DUE_S * hz) + 2 and landed.distance_to(elsewhere) < 1.5 and s.yard.way == _begun(game, s, landed, ride["way"]),
		"planned %s, landed after %d tick(s), %.1f m from the ball, way %.0f" % [planned, late, landed.distance_to(elsewhere), s.yard.way])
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
