extends SceneTree
# guards: src/world/destructibles.gd hit_piece

const Destructibles := preload("res://src/world/destructibles.gd")
const Seen := preload("res://tests/support/breakables_seen.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("crown_crews_test")
var g


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 90
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	g.ctx.calm = T.plant_active("--matrix")
	g.flow.enter_stage(6, Vector3.ZERO, false)
	g.ctx.calm = true
	await physics_frame
	await physics_frame
	if T.plant_active("--matrix"):
		await _matrix()
	elif T.plant_active("--fall"):
		await _fall()
	elif T.plant_active("--route"):
		await _landing_approach()
		await _raft()
	else:
		_check_fronts()
		await _groups()
	g.free()
	quit(t.verdict())


func _check_fronts() -> void:
	var fronts := {"crown_meander_seep": Vector3(6, 12, 6), "crown_apron_radio": Vector3(6, 4.5, 4),
		"highdraft_storm_bunker": Vector3(4.6, 5.4, 3.2)}
	for id in fronts:
		var sites: Array = g.world.activities.sites.filter(func(s): return s.row_id == id)
		t.check(id + " has no duplicate loot box", not g.world.interact.devices.any(
			func(d): return is_instance_valid(d) and d.id == "find_" + id))
		if not t.check(id + " has one breakable front", sites.size() == 1):
			continue
		var site = sites[0]
		var solid := site.wall.get_child(0) as CollisionShape3D
		t.eq(id + " fits its breakable scenery", solid.shape.size, fronts[id])
		t.check(id + " is its own clue", site.get_meta("front", "") == "own"
			and not site.view.visible and not site.view.ring.visible
			and site.find_child("CacheShell", true, false) == null)
		t.check(id + " holds back the log until the break", site.wall.name == "FrontWall"
			and not site.get_node("FrontBoardMount").visible and not site.get_node("RoomLog").visible)


class Target extends Node3D:
	var kind := "line_cutter"
	var last_damage_source := ""
	var hp := 200.0
	var force := 0.0

	func knock(_direction: Vector3, value: float) -> void:
		force = value

	func take_damage(damage: float) -> void:
		hp -= damage


func _plant(name: String) -> bool:
	return T.plant_active("--plant-all") or T.plant_active("--plant-" + name)


func _hit(id: String) -> void:
	var pieces = g.ctx.destructibles
	pieces.hit_piece(id, "ram", 100, pieces.bounds_of(id).get_center(), Vector3.BACK, 14)


func _ids() -> Array[String]:
	var ids: Array[String] = []
	var park = g.ctx.terrain.map().park
	for home in park.home_rows:
		ids.append("camp_" + String(home.id))
	for row in park.destructible_rows:
		ids.append(row.id)
	for row in park.event_rows:
		for at in row.effect.get("jars", []):
			ids.append("charge_jar_%d_%d" % at)
	return ids


func _groups() -> void:
	var ids := _ids()
	var d = g.world.director
	var pieces = g.ctx.destructibles
	var works = g.world.crown_works
	var field = g.world.strike_field()
	var locks = g.world.locks
	t.check("summit crew starts armed", locks.yard_ahead() and not locks.lock_row().waves.is_empty())
	t.eq("five machines and 28 targets", ids.size(), 33)
	for row in g.ctx.terrain.map().park.home_rows:
		var id: String = row.id
		var home: Dictionary = d.home_row(id)
		t.check("staffed " + id, d.home_live(id) and pieces.has_piece("camp_" + id))
		d.arrivals.append({"kind": d.KIND_NAMES.find(home.enemy), "at": home.at, "left": 5.0})
		if not _plant("home"):
			if id == "mast_cutters":
				var shears: Vector3 = pieces.body_of("camp_" + id).position
				pieces.hit_piece("camp_" + id, "damage", 200.0, shears, Vector3.BACK, 14.0)
				t.eq("autofire leaves the shears for the roller", pieces.state_of("camp_" + id), "intact")
			if id == "gauntlet_anchor_crew":
				var crane: Vector3 = pieces.body_of("camp_" + id).position
				pieces.hit_piece("camp_" + id, "damage", 4.0, crane, Vector3.BACK, 14.0)
				pieces.hit_piece("camp_" + id, "smash", 4.0, crane, Vector3.BACK, 14.0)
			_hit("camp_" + id)
		t.check("stops " + home.enemy, not d.home_live(id) and d.arrivals.is_empty() and d.request_arrivals(home.enemy, 1, Vector2.ZERO, Vector2.UP) == 0)
		var lock: Dictionary = locks.lock_row()
		t.check("no summit wave or sentry for " + home.enemy,
			lock.get("sentry", {}).get("kind") != home.enemy and lock.get("waves", []).all(func(wave): return not home.enemy in wave))
		d.arrivals.clear()
	# Five crews each throw five pieces before the next render. At the pool cap
	# the first piece must relinquish its overrides before Godot deletes it.
	var retired := 0
	for part in pieces.get_children():
		if part is MeshInstance3D and part.is_queued_for_deletion() and part.name.begins_with("Part_"):
			retired += 1
			for surface in part.get_surface_override_material_count():
				t.check("evicted debris releases surface %d" % surface, part.get_surface_override_material(surface) == null)
	t.check("crew hits overflow the live debris pool", retired > 0 and Seen.thrown_parts(pieces) == pieces.CAMP_DEBRIS_CAP)
	var panel: Node3D = works.get_node("TensionedCorner")
	var stood: Vector3 = g.player.shown_position()
	works.step(works.RELEASE_DELAY)
	for beat in 4:
		var previous := panel.rotation.z
		works.step(0.17)
		t.check("deck moves one step on cut %d" % (beat + 1), panel.rotation.z > previous + 0.12)
		var caught := panel.rotation.z
		if beat == 3 and not _plant("sheet"):
			g.player.reset_to(panel.to_global(Vector3(-13, -0.2, 0)), Vector3.ZERO)
		works.step(0.03)
		t.check("deck catches after cut %d" % (beat + 1), is_equal_approx(panel.rotation.z, caught))
	works.step(1.0 / Engine.physics_ticks_per_second)
	t.check("the lowered sheet stays open while the ball passes through it", not works.ledge_open())
	g.player.reset_to(stood, Vector3.ZERO)
	works.step(1.0 / Engine.physics_ticks_per_second)
	t.check("winch lowers corner", works.ledge_open() and pieces.state_of("yard_peg_1") == "shattered")
	var foe := Target.new()
	root.add_child(foe)
	foe.add_to_group("enemy")
	foe.position = g.ctx.terrain.drop_point(0, -651, 0)
	if not _plant("freight"):
		_hit("freight_bale_1")
	for i in 55:
		works.step(1.0 / Engine.physics_ticks_per_second)
	t.check("loose freight bowls over a cutter", foe.force > 0 and foe.last_damage_source == "freight")
	foe.free()
	for i in 4:
		if i != 3 or not _plant("kite"):
			_hit("storm_kite_%d" % (i + 1))
		if i >= 2:
			_cadence(field.carry, i == 3)
	var pops := []
	g.events.world_fact.connect(func(kind, at):
		if kind == "lightning_mark_landed":
			pops.append(at))
	if not _plant("jar"):
		_hit("charge_jar_41_137")
	t.eq("the ram gives a full bolt immediately", field.carry.seconds_left(), field.carry.FUSE_S)
	field.carry.spend()
	for i in 4:
		await physics_frame
	t.check("one uncharged jar fires all four", pops.size() == 4 and pieces.state_of("charge_jar_45_143") == "shattered", str(pops))
	t.eq("chained jars cannot refill a spent bolt", field.carry.seconds_left(), 0.0)
	t.check("other bank stays live", pieces.state_of("charge_jar_-52_202") == "intact")
	for i in 6:
		if i != 5 or not _plant("meter"):
			_hit("meter_cabinet_%d" % (i + 1))
		t.eq("bell after cabinet %d" % (i + 1), works.warden_chunk_loose(), i == 5)
	g.events.stage_content_cleared.emit("arena")
	g.events.boss_arena_entered.emit()
	t.check("Warden inherits loose chunk", g.world.warden_chunk_loose())
	g.events.stage_content_cleared.emit("arena_retry")
	t.check("Warden retry keeps the loose chunk", g.world.warden_chunk_loose())
	g.flow.enter_stage(6, Vector3.ZERO, true)
	works = g.world.crown_works
	pieces = g.ctx.destructibles
	if _plant("retry"):
		_hit("meter_cabinet_1")
	t.check("retry restores all pieces", ids.all(func(id): return pieces.state_of(id) == "intact"))
	t.check("retry restores crews and bell", not works.ledge_open() and not g.world.warden_chunk_loose() and g.world.director.live_homes().size() == 5)
	_cadence(g.world.strike_field().carry, false)
	for i in 4:
		if i != 3 or not _plant("peg"):
			_hit("yard_peg_%d" % (i + 1))
		works.step(1.0)
		t.eq("peg %d" % (i + 1), works.ledge_open(), i == 3)


# Counted from a beat over 24 seconds: a needle strikes on the park's tick, every fourth beat once the
# kites are free and every sixth while they are held. The warning before it is as long either way.
func _cadence(carry, freed: bool) -> void:
	var every := 4 if freed else 6
	var parks_tick = g.ctx.work_tick
	for hz in [60, 90, 120]:
		var tick := _steady_tick()
		g.ctx.work_tick = tick
		carry.reset()
		var step := 1.0 / float(hz)
		var beats: Array[int] = []
		var seconds: Array[String] = []
		var off_beat := 0.0
		for i in 24 * hz:
			var was_live: bool = carry.live()
			var warns: bool = carry.needle().is_finite() and not was_live
			tick.step(step)
			var lost: bool = _plant("lost") and beats.size() == 4 and tick.work() < beats[3] + every - 1.0 / tick.PERIOD_S + 0.1
			carry.step(step * (2.0 if freed and warns and _plant("short") else 1.0), Vector3(5, 30, -560), Vector3.BACK, lost)
			if not was_live and carry.live():
				beats.append(roundi(tick.work()))
				seconds.append("%.2f" % ((i + 1) * step))
				off_beat = maxf(off_beat, absf(tick.work() - beats[-1]) * tick.PERIOD_S)
		var gaps := range(1, beats.size()).map(func(n): return beats[n] - beats[n - 1])
		var crew := "%s kites at %d Hz" % ["free" if freed else "held", hz]
		print("  %s strike at %s s" % [crew, ", ".join(seconds)])
		t.eq("strikes over 24 seconds, " + crew, beats.size(), 9 if freed else 6)
		t.check("%d beats from strike to strike, %s" % [every, crew], gaps.size() > 1 and gaps.all(func(gap): return gap == every), str(gaps))
		t.check("every strike falls on a beat, " + crew, off_beat <= step * 2.0 + 0.001, "%.3f s off" % off_beat)
	g.ctx.work_tick = parks_tick
	carry.reset()


# A park's tick of its own, of a run whose first late beat comes after the count.
func _steady_tick() -> WorkTick:
	var tick := WorkTick.new()
	for run_seed in 100:
		tick.start(run_seed, 6)
		if range(1, 38).all(func(turn): return is_equal_approx(tick.until((turn - 0.5) * tick.PERIOD_S), turn * tick.PERIOD_S)):
			return tick
	t.check("a run without a late beat in the first 25 seconds", false)
	return tick


# Repeat each live collider above the park. Measure forward speed in Jolt
# without slope acceleration, side impacts, neighbouring chains or enemies.
func _matrix() -> void:
	var pieces = g.ctx.destructibles
	var slot := 0
	for id in _ids():
		var body: StaticBody3D = pieces.body_of(id)
		var size: Vector3 = body.get_child(0).shape.size
		var forward := body.basis.z
		for speed in [14.0, 26.0, 43.0]:
			var at := Vector3(20 * (slot % 10), 300, 20 * (slot / 10))
			slot += 1
			var copy := "trial_%d" % slot
			pieces.add_piece({"id": copy, "at": at, "size": size, "tier": pieces.tier_of(id),
				"yaw_deg": rad_to_deg(body.rotation.y), "break_by": pieces.break_by_of(id), "hp": _hp(pieces, id)})
			g.player.reset_to(at - forward * (size.z / 2.0 + 1.0 + speed * 0.065), forward * speed)
			var before := forward.dot(g.player.state.velocity)
			for i in 12:
				await physics_frame
			var after := forward.dot(g.player.state.velocity)
			var floor_rate := 0.85 if id.begins_with("camp_") else 0.95
			t.check("ram " + id, pieces.state_of(copy) == "shattered" and after > before * floor_rate, "%.3f %.3f" % [before, after])


# Roll across the old slickrock obstruction at z=-482.5, including both shoulders.
func _landing_approach() -> void:
	for x in [-4, 0, 4]:
		g.player.reset_to(g.ctx.terrain.drop_point(x, -507, 1.08), Vector3.BACK * 26.0)
		g.camera.snap(Vector3.BACK)
		var slowest := INF
		for tick in 2 * Engine.physics_ticks_per_second:
			await physics_frame
			slowest = minf(slowest, g.player.state.velocity.z)
			if g.player.shown_position().z >= -463.0:
				break
		t.check("roll to the first thrower at x=%d" % x, g.player.shown_position().z >= -463.0 and slowest > 20.0,
			"minimum %.1f m/s" % slowest)


# The baked walking graph cannot see a jump or a dropped sheet. Follow
# the rolling line from the Yard through the winch and across the gap.
func _raft() -> void:
	var hz := Engine.physics_ticks_per_second
	var pieces = g.ctx.destructibles
	# Run in from the Yard. No wings, jump, boost or steering correction
	# from the game. After the corner opens the canvas must carry us.
	var approach := Vector3(-37, 0, -9).normalized()
	g.player.reset_to(g.ctx.terrain.drop_point(-18, -163, 1.15), approach * 26)
	g.camera.snap(approach)
	var low := INF
	for tick in 15 * hz:
		var at: Vector3 = g.player.shown_position()
		low = minf(low, at.y)
		if tick % (hz / 2) == 0:
			print("YARD ", tick, " ", at, " ", g.player.state.velocity)
		if pieces.state_of("camp_needle_kites") == "shattered":
			break
		var target := Vector3(-265, 0, -150)
		if at.x > -55:
			target = Vector3(-55, 0, -172)
		elif at.x > -175:
			target = Vector3(-182, 0, -185)
		var to := target - at
		to.y = 0.0
		var velocity: Vector3 = g.player.planar_velocity()
		var steer := to.normalized() * maxf(velocity.length(), 20.0) - velocity
		g.camera.yaw = rotate_toward(g.camera.yaw, atan2(-to.x, -to.z), PI / hz)
		var stick := steer.rotated(Vector3.UP, -g.camera.yaw)
		g.player.source.hold = {"move": Vector2(stick.x, -stick.z).normalized()}
		await physics_frame
	t.check("rolled all the way above the recovery net", low > 38.0)
	t.eq("west capstan across live canvas", pieces.state_of("camp_alcove_anchor_crew"), "shattered")
	t.eq("kite winch from Yard without a warp", pieces.state_of("camp_needle_kites"), "shattered")
	print("RAFT ", g.player.shown_position(), " ", g.player.state.velocity)


# Start where a roller missed the Landing while lining up a cache.
# Leave the controls alone all the way back onto canvas.
func _fall() -> void:
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		g.player.reset_to(Vector3(92, 19, -637), Vector3(10, -36, 0))
		var low := INF
		var high := -INF
		var landed := false
		for tick in 10 * hz:
			await physics_frame
			var at: Vector3 = g.player.shown_position()
			low = minf(low, at.y)
			high = maxf(high, at.y)
			if tick % (hz / 2) == 0:
				print("FALL ", hz, " ", tick, " ", at, " ", g.player.state.velocity)
			if tick > hz and g.player.state.grounded and at.y > 20:
				landed = true
				break
		t.check("net returns a fall at %d Hz" % hz, low < 18.0 and high > 50.0 and landed)

		# An ordinary Landing recovery can peak below the 136 m rim.
		g.player.reset_to(g.ctx.terrain.drop_point(112, 520, 1.15), Vector3.RIGHT * 20.0)
		g.camera.snap(Vector3.RIGHT)
		low = INF
		landed = false
		for tick in 12 * hz:
			await physics_frame
			var at: Vector3 = g.player.shown_position()
			low = minf(low, at.y)
			if low < 18.0 and g.player.state.grounded and at.y > 128.0:
				landed = true
				break
		t.check("net returns to the bowl rolling at %d Hz" % hz, landed and g.player.planar_velocity().length() > 15.0)


func _hp(pieces: Destructibles, id: String) -> float:
	return pieces.hp_of(id)
