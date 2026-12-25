# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-crate-falls -> [90 Hz Crown: the crate stays on the ground it left]
extends SceneTree

# World 3's Hauler does not charge. It carries its crate to the nearest edge and stands heavy there. While it lifts its
# slab to strike it is light, and one hard ram sends it over. (a) it walks to an edge by itself; (b) a hard ram while
# it lifts its slab throws it over and that wins the job; (c) its crate stays on the ground it left, not in the gap;
# (d) a rolling ball picks it up there; (e) the job counts, once. All at 60, 90 and 120 Hz, each with another run.
# (f) Every place a run can give the Hauler has an edge.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const SEEDS := {60: 7, 90: 23, 120: 58}
const STAGES := {5: "Islands", 6: "Crown"}
const WALK_S := 45.0
const RAMS := 4
const RAM_S := 3.0
const RAM_MPS := 34.0
const RUN_UP_M := 7.0
const LIFT_S := 12.0
const BALL_UP_M := 1.05
const PICKUP_S := 1.5
const SHEER_M := 2.0
const GROUND_M := 4.0
const EXPECTED_CHECKS := 45

var _game
var _done := []
var _t := preload("res://tests/support/t.gd").new("hauler_over_edge_test")


func _initialize() -> void:
	_run()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.events.activity_done.connect(func(id: String, _at: Vector3): _done.append(id))
	for stage: int in STAGES:
		_every_place(stage)
	var hz_before := Engine.physics_ticks_per_second
	for hz: int in SEEDS:
		Engine.physics_ticks_per_second = hz
		_game.ctx.rng.seed = SEEDS[hz]
		for stage: int in STAGES:
			_game.run.run_seed = _hauler_run(stage, SEEDS[hz])
			_game.flow.enter_stage(stage, Vector3.ZERO, false)
			await _frames(30)
			await _over_the_edge("%d Hz %s" % [hz, STAGES[stage]])
	Engine.physics_ticks_per_second = hz_before
	_t.eq("expected check count", _t.checks + 1, EXPECTED_CHECKS)
	_game.free()
	await _frames(2)
	quit(_t.verdict())


# The first run from `from` on whose job in this park is the Hauler.
func _hauler_run(stage: int, from: int) -> int:
	var title: String = _game.ctx.terrain.map_for(stage).title
	for run_seed in range(from, from + 64):
		_game.run.run_seed = run_seed
		if LockRows.job(title, ParkDefs.rotation_seed(_game.run)) == LockRows.HAULER:
			return run_seed
	return from


func _every_place(stage: int) -> void:
	var map = _game.ctx.terrain.map_for(stage)
	var without := []
	var places := 0
	for row: Dictionary in map.park.activity_rows:
		if row.activity != "hauler_bounty":
			continue
		for place: Dictionary in [row] + row.get("alts", []):
			var at: Array = place.get("at", row.at)
			places += 1
			var spot := Vector3(at[0], 0.0, at[1])
			if IslandEdge.nearest_break(_game.ctx.terrain, spot, BallastHeavy.SEEK, BallastHeavy.RIM_DROP).is_empty():
				without.append(at)
	_t.check("%s: every place a run can give it has an edge" % STAGES[stage], places > 0 and without.is_empty(),
			"%d places, without an edge %s" % [places, without])


# The parked ball takes every blow meant for a player who moves, so it is kept alive.
func _put(at: Vector3, velocity := Vector3.ZERO) -> void:
	_game.run.hp = _game.run.max_hp
	_game.player.reset_to(at, velocity)


func _over_the_edge(land: String) -> void:
	var s = _game.world.activities.site("hauler_bounty")
	if not _t.check("%s: a Hauler waits" % land, s != null and is_instance_valid(s.brute) and s.brute.get("rim") != null):
		return
	var hauler = s.brute
	var home: Vector3 = s.global_position
	# From its own place, near enough to wake it.
	for i in int(WALK_S * Engine.physics_ticks_per_second):
		_put(_game.ctx.terrain.drop_point(home.x, home.z, BALL_UP_M))
		await physics_frame
		if hauler.posted and is_instance_valid(hauler.stake):
			break
	var rim: Dictionary = hauler.rim
	var beyond: Vector3 = rim.at + rim.dir * IslandEdge.STEP
	_t.check("%s: it walks to an edge by itself, not to a slope" % land, hauler.posted
			and _game.ctx.terrain.height(beyond.x, beyond.z) < _game.ctx.terrain.height(rim.at.x, rim.at.z) - SHEER_M,
			"%s, rim %s" % [hauler.global_position, rim])
	_t.check("%s: stopping it is this run's job" % land, "hauler_bounty" in _game.world.locks.job_remaining())
	_done.clear()
	var gone := [false]
	var on_gone := func(kind: String, _at: Vector3):
		gone[0] = gone[0] or kind == hauler.kind
		if _t.plant_active("--plant-crate-falls"):
			hauler.ringed_out = false
	_game.events.enemy_ringed_out.connect(on_gone)
	var rams := 0
	while rams < RAMS and not s.done and is_instance_valid(hauler):
		rams += 1
		var stands: Vector3 = hauler.global_position
		var from: Vector3 = stands - rim.dir * RUN_UP_M
		from = _game.ctx.terrain.drop_point(from.x, from.z, BALL_UP_M)
		# Along the ground, as a rolling ball comes. Level, it would fly over the machine on a slope.
		var into: Vector3 = _game.ctx.terrain.drop_point(stands.x, stands.z, BALL_UP_M) - from
		for i in int(LIFT_S * Engine.physics_ticks_per_second):
			if hauler.phase == hauler.Phase.WARN:
				break
			_put(from)
			await physics_frame
		_put(from, into.normalized() * RAM_MPS)
		for i in int(RAM_S * Engine.physics_ticks_per_second):
			await physics_frame
			if s.done:
				break
	_game.events.enemy_ringed_out.disconnect(on_gone)
	_t.check("%s: a hard ram while it lifts its slab throws it over the edge, and that wins" % land,
		s.done and gone[0], "%d rams" % rams)
	_t.check("%s: the job counts, once" % land, _done.count("hauler_bounty") == 1
			and _game.world.locks.job_remaining().is_empty(), "%s, left %s" % [_done, _game.world.locks.job_remaining()])
	if not _t.check("%s: the crate stays on the ground it left" % land,
			is_instance_valid(s.pickup) and absf(s.pickup.global_position.y - rim.at.y) < GROUND_M,
			str(s.pickup.global_position) if is_instance_valid(s.pickup) else "no crate"):
		return
	var crate: Vector3 = s.pickup.global_position
	var parts := [0]
	var on_part := func(_id: String, source: String): parts[0] += int(source == s.rule.pay.source)
	_game.events.part_gained.connect(on_part)
	var along: Vector3 = rim.dir.cross(Vector3.UP)
	var start := crate - along * 5.0
	_put(_game.ctx.terrain.drop_point(start.x, start.z, BALL_UP_M), along * 12.0)
	for i in int(PICKUP_S * Engine.physics_ticks_per_second):
		await physics_frame
		if s.pickup_taken:
			break
	_game.events.part_gained.disconnect(on_part)
	_t.eq("%s: a rolling ball picks it up there" % land, parts[0], 1)
