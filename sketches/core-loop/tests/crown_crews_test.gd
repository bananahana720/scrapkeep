extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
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
	else:
		await _groups()
	g.free()
	quit(t.verdict())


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
			_hit("camp_" + id)
		t.check("stops " + home.enemy, not d.home_live(id) and d.arrivals.is_empty() and d.request_arrivals(home.enemy, 1, Vector2.ZERO, Vector2.UP) == 0)
		var lock: Dictionary = locks.lock_row()
		t.check("no summit wave or sentry for " + home.enemy,
			lock.get("sentry", {}).get("kind") != home.enemy and lock.get("waves", []).all(func(wave): return not home.enemy in wave))
		d.arrivals.clear()
	works.step(1.0)
	t.check("winch lowers corner", works.ledge_open() and pieces.state_of("yard_peg_1") == "shattered")
	var foe := Target.new()
	root.add_child(foe)
	foe.add_to_group("enemy")
	foe.position = g.ctx.terrain.drop_point(22, -649, 0)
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
	for i in 4:
		await physics_frame
	t.check("one uncharged jar fires all four", pops.size() == 4 and pieces.state_of("charge_jar_45_143") == "shattered", str(pops))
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


func _cadence(carry, freed: bool) -> void:
	for hz in [60, 90, 120]:
		carry.reset()
		var strikes := 0
		for i in 8 * hz:
			var was_live: bool = carry.live()
			carry.step(1.0 / hz, Vector3(5, 30, -560), Vector3.BACK)
			if not was_live and carry.live():
				strikes += 1
		t.eq("strikes over eight seconds at %d Hz" % hz, strikes, 4 if freed else 2)
	carry.reset()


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
				"yaw_deg": rad_to_deg(body.rotation.y), "break_by": pieces.break_by_of(id), "hp": pieces.max_hp_of(id)})
			g.player.reset_to(at - forward * (size.z / 2.0 + 1.0 + speed * 0.065), forward * speed)
			var before := forward.dot(g.player.state.velocity)
			for i in 12:
				await physics_frame
			var after := forward.dot(g.player.state.velocity)
			var floor_rate := 0.85 if id.begins_with("camp_") else 0.95
			t.check("ram " + id, pieces.state_of(copy) == "shattered" and after > before * floor_rate, "%.3f %.3f" % [before, after])
