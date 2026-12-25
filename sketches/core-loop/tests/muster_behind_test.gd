extends SceneTree
# A called crew arrives from behind, across 60 / 90 / 120 Hz:
# - The ring lands with the ball in its middle; the first machine stands on the side the ball rolls away from, in
#   eight directions at 28 m/s.
# - A landing held up by bad ground past MUSTER_LATE_S gives a second, short call before it lands.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEED := 28.0
const EXPECTED_CHECKS := 6

var _t := T.new("muster_behind_test")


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


# Holds the ball on `spot` until `left` ticks before the siren ends.
func _until_siren_ends(game, s, spot: Vector2, left: int) -> void:
	var hz := Engine.physics_ticks_per_second
	for tick in 8 * hz:
		if s.yard_called and s.yard_siren <= float(left) / hz:
			return
		await _hold_at(game, spot, Vector3.ZERO, 1)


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

	var wrong := []
	var nearest := INF
	var arrived := 0
	for k in 8:
		announced.clear()
		var s = await _fresh_stage(game, called_seed)
		var spot := _pick_spot(game, s, true)
		var way := Vector2.from_angle(TAU * k / 8.0)
		await _until_siren_ends(game, s, spot, 2)
		# The ball sets off just before the siren ends, so the ring lands under it at full speed.
		var vel := Vector3(way.x, 0.0, way.y) * SPEED
		for tick in 6:
			await _hold_at(game, spot + way * SPEED * tick / hz, vel, 1)
			if not s.pack.is_empty():
				break
		if s.pack.is_empty():
			continue
		arrived += 1
		var ball: Vector3 = game.player.shown_position()
		var machine: Vector3 = s.pack[0].global_position
		var to := Vector2(machine.x - ball.x, machine.z - ball.z)
		nearest = minf(nearest, to.length())
		if to.normalized().dot(way) > -0.8:
			wrong.append("%s: %.0f m at %.0f degrees off its way" % [way, to.length(), rad_to_deg(absf(way.angle_to(to)))])
	_t.check("%d Hz: in eight directions the first machine comes from behind the ball, a ring's width off" % hz,
		arrived == 8 and wrong.is_empty() and nearest > 20.0, "%d arrived, nearest %.1f m, in front %s" % [arrived, nearest, wrong])

	announced.clear()
	var s = await _fresh_stage(game, called_seed)
	var clear := _pick_spot(game, s, true)
	var bad := _pick_spot(game, s, false)
	var acts = game.world.activities
	await _until_siren_ends(game, s, clear, 2)
	await _hold_at(game, bad, Vector3.ZERO, int((acts.MUSTER_LATE_S + 1.0) * hz))
	var waited: bool = not s.started and announced.size() == 1
	var ticks := 0
	while not s.started and ticks < 3 * hz:
		await _hold_at(game, clear, Vector3.ZERO, 1)
		ticks += 1
	var lead := float(ticks) / hz
	_t.check("%d Hz: a late landing is called a second time, that long before it" % hz,
		waited and s.started and announced == [float(s.rule["siren_s"]), acts.MUSTER_RECALL_S] and absf(lead - acts.MUSTER_RECALL_S) < 0.1,
		"waited %s, announced %s, landed %.2f s after clear ground" % [waited, announced, lead])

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
