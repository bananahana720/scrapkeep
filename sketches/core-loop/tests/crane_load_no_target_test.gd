extends SceneTree
# guards: src/combat/combat.gd _hooked_foe _fire_cannon_lane _pick_pack_relay_target
# A load on his crane holds the line and is no enemy. With the hook in it the pack relay strikes the enemy
# nearby and not the load, and a line skill goes off at the hook as it does on a wall.
# The same goes for a planted stake, and for the spark a biting hook throws (live_line): it strikes a machine or nothing.
# PLANT --plant-load-as-foe -> [line_splicer the relay strikes the enemy, not the load on the hook]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Combat := preload("res://src/combat/combat.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const Stakes := preload("res://src/combat/stakes.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Build := preload("res://src/build/build.gd")
const T := preload("res://tests/support/t.gd")
const PILOTS := ["line_splicer", "runner_gunner", "tarn", "tally"]
const RELAY_PARTS := ["cap_relay", "overcharge_coil"]

var _t := T.new("crane_load_no_target_test")
var _game
var _load
var _struck := []
var _fired := []


func _initialize() -> void:
	_run()


func _run() -> void:
	for pilot: String in PILOTS:
		_game = Game.new()
		_game.test_mode = true
		root.add_child(_game)
		while _game.flow == null:
			await physics_frame
		await physics_frame
		_struck.clear()
		_fired.clear()
		_game.player.source = Intent.Scripted.new()
		_game.ctx.calm = true
		_game.events.enemy_struck.connect(func(enemy: Node3D, _kind: String, _force: float): _struck.append(enemy))
		_game.events.line_skill_fired.connect(func(_id: String, target: Node3D, _at: Vector3, on: String): _fired.append([on, target]))
		await _hook(pilot)
		_relay(pilot)
		await _skill(pilot)
		await _spark(pilot)
		_game.free()
		await process_frame
	quit(_t.verdict())


# The pilot on the floor of the bowl with the line in a hanging load.
func _hook(pilot: String) -> void:
	_game.flow.press_start()
	_game.flow.choose_class(_game.flow.classes.map(func(def): return def.id).find(pilot))
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_game.run.set_max_hp(1.0e6)
	_game.run.parts.append_array(RELAY_PARTS)
	_game.build.recompute()
	var boss = _game.boss
	_load = boss.works.loads[0]
	boss.works.lift(0, _game.player.shown_position(), _game.run)
	for i in 4 * Engine.physics_ticks_per_second:
		if not _load.is_dead():
			break
		await physics_frame
	boss.set_physics_process(false)
	var at: Vector3 = _load.global_position + (_load.global_position - boss.arena.global_position).slide(Vector3.UP).normalized() * 6.0
	at.y = boss.arena.ground(at) + 1.05
	_game.player.reset_to(at, Vector3.ZERO)
	_game.player.grapple_to(_load.global_position, Vector3.UP, _load)
	_t.check("%s (premise) the hook is in a hanging load" % pilot, _game.player.kit.hooked and _game.player.kit.anchor_body == _load and not _load.is_dead())


func _relay(pilot: String) -> void:
	var ball: Vector3 = _game.player.ball_position()
	var foe: Node3D = _game.combat.spawn_enemy("chaser", ball + Vector3(4.0, 0.5, 0.0))
	if T.plant_active("--plant-load-as-foe"):
		var machine := _foe(_load.global_position)
		var player: PlayerBall = _game.player
		player.grapple_to(machine.global_position, Vector3.UP, machine)
	_struck.clear()
	var hits: int = _game.combat.trigger_pack_relay(ball, "test", [foe])
	_t.check("%s the relay strikes the enemy, not the load on the hook" % pilot, hits == 1 and _struck == [foe], "%d hits, struck %s" % [hits, _struck])
	foe.queue_free()


func _skill(pilot: String) -> void:
	_game.player.abilities.refill()
	_game.player.source.press = {"line_pressed": true, "line_held": true}
	await physics_frame
	_game.player.source.press = {"line_released": true}
	for i in 30:
		await physics_frame
		if not _fired.is_empty():
			break
	_t.eq("%s a line skill goes off at the hook, not at the load" % pilot, _fired.map(func(f): return f[0]), ["world"])


# The hook bites with nobody near, then with an enemy near, and then an enemy alone.
func _spark(pilot: String) -> void:
	var combat: Combat = _game.combat
	var run: RunState = _game.run
	var build: Build = _game.build
	run.parts.append("live_line")
	build.recompute()
	var home: Vector3 = _game.boss.arena.global_position + Vector3(0.0, 40.0, 60.0)
	_load.global_position = home
	_none("%s no spark for a load with nobody near" % pilot, await _bite(_load))
	var stakes: Stakes = combat.ultimate.stakes
	var stake: Node3D = stakes.plant(home)
	_none("%s no spark for a stake with nobody near" % pilot, await _bite(stake))
	var far := _foe(home + Vector3(200.0, 0.0, 0.0))
	_none("%s the relay does not strike a stake on the hook" % pilot, combat.trigger_pack_relay(home, "test", [far]))
	var near := _foe(home + Vector3(4.0, 0.0, 0.0))
	var sparks := await _bite(stake)
	var _near_ok := _t.check("%s the spark strikes the enemy near the stake" % pilot, sparks == 1 and _struck == [near], "%d sparks, struck %s" % [sparks, _struck])
	var alone := _foe(home + Vector3(-60.0, 0.0, 0.0))
	sparks = await _bite(alone)
	var _alone_ok := _t.check("%s the spark strikes an enemy bitten alone" % pilot, sparks == 1 and _struck == [alone], "%d sparks, struck %s" % [sparks, _struck])


func _none(label: String, count: int) -> void:
	var _ok := _t.check(label, count == 0, "%d" % count)


func _foe(at: Vector3) -> Node3D:
	var combat: Combat = _game.combat
	var foe: Node3D = combat.spawn_enemy("chaser", at)
	foe.set_physics_process(false)
	foe.set("hp", 1.0e6)
	return foe


# How many sparks one bite throws, once the last one has cooled down.
func _bite(body: Node3D) -> int:
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var combat: Combat = _game.combat
	var orbitals: OrbitalSatellites = combat.orbitals
	var player: PlayerBall = _game.player
	var before := orbitals.proc_count("live_line")
	player.reset_to(body.global_position + Vector3(0.0, 0.0, 8.0), Vector3.ZERO)
	_struck.clear()
	player.grapple_to(body.global_position, Vector3.UP, body)
	return orbitals.proc_count("live_line") - before
