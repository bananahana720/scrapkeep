extends SceneTree
# A called crew arrives from behind, across 60 / 90 / 120 Hz:
# - The ring lands with the ball in its middle; the first machine stands on the side the ball rolls away from, in
#   eight directions at 28 m/s.
# - A ball a little off free ground gets its crew within a second, in a ring that holds it.
# - No ring comes down while the ball is high over the ground.
# - A landing held up by bad ground past MUSTER_LATE_S gives a second, short call before it lands.
# - A ball that comes to rest a little off free ground after such a delay gets its crew after one or two calls.
# - Free ground that lies between the eight bearings the search asks first is found too.
# - A Warden's fight that begins during the siren drops the call.
# - Near a structure the ground is no room for a ring, and no machine lands on one.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SPEED := 28.0
const HIGH_M := 12.0
const EXPECTED_CHECKS := 27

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


# A place without room whose nearest free place is between `least` and `most` metres off, at 24 bearings and every 3 m.
func _pick_off(game, s, least: float, most: float, reach := 80, step := 8) -> Vector2:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])
	var acts = game.world.activities
	for ox in range(-reach, reach + 1, step):
		for oz in range(-reach, reach + 1, step):
			var p := row + Vector2(ox, oz)
			if acts.clear_ground(PackedVector2Array([p]), ring, s):
				continue
			var free := INF
			for off in range(3, 40, 3):
				for k in 24:
					if free == INF and acts.clear_ground(PackedVector2Array([p + Vector2.from_angle(TAU * k / 24.0) * off]), ring, s):
						free = off
				if free < INF or off > most:
					break
			if free >= least and free <= most:
				return p
	return Vector2.INF


# A place without room, with none within a short roll at most of the eight bearings the search asks, but at one or two.
# With `between` none of those is free, but one of the eight bearings between them is.
func _pick_beside(game, s, step: int, between := false) -> Vector2:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var acts = game.world.activities
	for ox in range(-300, 301, step):
		for oz in range(-300, 301, step):
			var p := row + Vector2(ox, oz)
			if acts.clear_ground(PackedVector2Array([p]), float(s.rule["ring"]), s):
				continue
			var level: float = game.ctx.terrain.height(p.x, p.y)
			var free := 0
			var free_between := 0
			for off in acts.MUSTER_WIDE_M:
				for k in 16:
					var at: Vector2 = p + Vector2.from_angle(TAU * k / 16.0) * off
					var fits := int(absf(game.ctx.terrain.height(at.x, at.y) - level) < 7.0 and acts.clear_ground(PackedVector2Array([at]), float(s.rule["ring"]), s))
					if k % 2 == 0:
						free += fits
					else:
						free_between += fits
			if (free == 0 and free_between > 0) if between else free in [1, 2]:
				return p
	return Vector2.INF


# A free place with a structure a ring's width behind a ball that rolls `way`.
func _pick_backed(game, s) -> Dictionary:
	var row := Vector2(s.global_position.x, s.global_position.z)
	var ring := float(s.rule["ring"])
	for ox in range(-300, 301, 12):
		for oz in range(-300, 301, 12):
			var p := row + Vector2(ox, oz)
			if not game.world.activities.clear_ground(PackedVector2Array([p]), ring, s):
				continue
			for k in 16:
				var way := Vector2.from_angle(TAU * k / 16.0)
				if _stands_in(game, p - way * ring, 1.5) != "":
					return {"at": p, "way": way}
	return {}


# The name of a fixed solid that stands on the ground within `wide` of `at`, asked with this test's own rays from above
# a ball's height down to the ground.
func _stands_in(game, at: Vector2, wide: float) -> String:
	var space: PhysicsDirectSpaceState3D = game.player.get_world_3d().direct_space_state
	for ring in [0.0, 0.5, 1.0]:
		for k in 1 if ring == 0.0 else 12:
			var p: Vector2 = at + Vector2.from_angle(TAU * k / 12.0) * wide * ring
			var ground: float = game.ctx.terrain.height(p.x, p.y)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, ground + 5.0, p.y), Vector3(p.x, ground + 1.2, p.y), 1)
			ray.hit_from_inside = true
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and hit.collider is StaticBody3D and not String(hit.collider.name).begins_with("Tile") \
					and not hit.collider.has_meta("destructible_id"):
				return String(hit.collider.name)
	return ""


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
		for tick in 6 + int(game.world.activities.MUSTER_DUE_S * hz):
			await _hold_at(game, spot + way * SPEED * tick / hz, vel, 1)
			if not s.pack.is_empty():
				break
		if s.pack.is_empty():
			continue
		arrived += 1
		var ball: Vector3 = game.player.shown_position()
		var machine: Vector3 = s.pack[0].global_position
		var to := Vector2(machine.x - ball.x, machine.z - ball.z)
		if _stands_in(game, Vector2(machine.x, machine.z), 2.0) != "":
			wrong.append("%s: on %s" % [way, _stands_in(game, Vector2(machine.x, machine.z), 2.0)])
		nearest = minf(nearest, to.length())
		if to.normalized().dot(way) > -0.8:
			wrong.append("%s: %.0f m at %.0f degrees off its way" % [way, to.length(), rad_to_deg(absf(way.angle_to(to)))])
	_t.check("%d Hz: in eight directions the first machine comes from behind the ball, a ring's width off" % hz,
		arrived == 8 and wrong.is_empty() and nearest > 20.0, "%d arrived, nearest %.1f m, in front %s" % [arrived, nearest, wrong])

	announced.clear()
	var s = await _fresh_stage(game, called_seed)
	var clear := _pick_spot(game, s, true)
	var bad := _pick_off(game, s, 38.0, INF, 300, 30)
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

	s = await _fresh_stage(game, called_seed)
	var backed := _pick_backed(game, s)
	var on := "no such place"
	if not backed.is_empty():
		await _until_siren_ends(game, s, _pick_spot(game, s, true), 2)
		for tick in hz:
			await _hold_at(game, backed.at, Vector3(backed.way.x, 0.0, backed.way.y) * 5.0, 1)
			if not s.pack.is_empty():
				break
		on = "no machine" if s.pack.is_empty() else _stands_in(game, Vector2(s.pack[0].global_position.x, s.pack[0].global_position.z), 2.0)
	_t.check("%d Hz: with a structure right behind the ball the first machine stands beside it" % hz, on == "", "%s, on '%s'" % [backed, on])

	announced.clear()
	s = await _fresh_stage(game, called_seed)
	clear = _pick_spot(game, s, true)
	await _hold_at(game, clear, Vector3.ZERO, hz, HIGH_M)
	var quiet: bool = not s.yard_called and announced.is_empty()
	await _until_siren_ends(game, s, clear, 2)
	await _hold_at(game, clear, Vector3.ZERO, hz, HIGH_M)
	var held: bool = not s.started
	await _hold_at(game, clear, Vector3.ZERO, int(0.3 * hz))
	_t.check("%d Hz: a ball high over the ground is not called, and its ring waits until it is down" % hz,
		quiet and held and s.started, "quiet %s, held %s, landed %s" % [quiet, held, s.started])

	announced.clear()
	s = await _fresh_stage(game, called_seed)
	clear = _pick_spot(game, s, true)
	var beside := _pick_off(game, s, 0.0, 16.0)
	await _until_siren_ends(game, s, clear, 2)
	ticks = 0
	while not s.started and ticks < 3 * hz:
		await _hold_at(game, beside, Vector3.ZERO, 1)
		ticks += 1
	var off := beside.distance_to(Vector2(s.global_position.x, s.global_position.z))
	_t.check("%d Hz: a ball a little off free ground gets its crew within a second, in a ring that holds it" % hz,
		s.started and ticks <= hz and off > 1.0 and off < float(s.rule["ring"]), "%.2f s, %.1f m off the middle" % [float(ticks) / hz, off])

	var rests := []
	for k in 4:
		announced.clear()
		s = await _fresh_stage(game, called_seed)
		clear = _pick_spot(game, s, true)
		var rest := _pick_beside(game, s, 20 + 7 * k)
		await _until_siren_ends(game, s, clear, 2)
		await _hold_at(game, clear, Vector3.ZERO, int((acts.MUSTER_LATE_S + 0.2) * hz), HIGH_M)
		ticks = 0
		while not s.started and ticks < 8 * hz:
			await _hold_at(game, rest, Vector3.ZERO, 1)
			ticks += 1
		rests.append({"at": rest, "landed": s.started, "calls": announced.size() - 1, "s": snappedf(float(ticks) / hz, 0.01)})
	_t.check("%d Hz: a ball that rests off free ground after a late landing gets its crew after one or two calls" % hz,
		rests.all(func(r): return r.landed and r.calls in [1, 2] and r.at != Vector2.INF), "%s" % [rests])

	var gap := _pick_beside(game, s, 20, true)
	s = await _fresh_stage(game, called_seed)
	clear = _pick_spot(game, s, true)
	await _until_siren_ends(game, s, clear, 2)
	ticks = 0
	while not s.started and ticks < 3 * hz:
		await _hold_at(game, gap, Vector3.ZERO, 1)
		ticks += 1
	_t.check("%d Hz: free ground between the eight bearings is found too, within two seconds" % hz,
		gap != Vector2.INF and s.started and ticks <= 2 * hz, "at %s, landed %s after %.2f s" % [gap, s.started, float(ticks) / hz])

	var ended := []
	var hears := func(id: String, how: String) -> void: if id == "stocktake_muster": ended.append(how)
	s = await _fresh_stage(game, called_seed)
	game.events.event_ended.connect(hears)
	clear = _pick_spot(game, s, true)
	await _until_siren_ends(game, s, clear, 3 * hz)
	game.flow.open_warden_fight()
	await _hold_at(game, clear, Vector3.ZERO, 4 * hz)
	_t.check("%d Hz: a Warden's fight that begins during the siren drops the call, and no crew comes" % hz,
		game.flow.engaged() and not s.yard_called and not s.started and ended == ["canceled"],
		"engaged %s, called %s, landed %s, ended %s" % [game.flow.engaged(), s.yard_called, s.started, ended])
	game.events.event_ended.disconnect(hears)

	var walls := 0
	var missed := []
	for gx in range(-16, 17):
		for gz in range(-16, 17):
			var at := Vector2(s.global_position.x + gx * 10.0, s.global_position.z + gz * 10.0)
			var what := _stands_in(game, at, 8.0)
			if what == "":
				continue
			walls += 1
			if acts.ground_fault(PackedVector2Array([at]), float(s.rule["ring"]), s) == "":
				missed.append("%s at %s" % [what, at])
	_t.check("%d Hz: no place with a structure in its middle has room for a ring" % hz, walls > 3 and missed.is_empty(),
		"%d places with one, missed %s" % [walls, missed])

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
