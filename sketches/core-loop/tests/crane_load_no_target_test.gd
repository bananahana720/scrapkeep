extends SceneTree
# guards: src/combat/combat.gd _hooked_foe _fire_cannon_lane _pick_pack_relay_target
# A load on his crane holds the line and is no enemy. With the hook in it the pack relay strikes the enemy
# nearby and not the load, and a line skill goes off at the hook as it does on a wall.
# PLANT --plant-load-as-foe -> [line_splicer the relay strikes the enemy, not the load on the hook]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Augments := preload("res://src/movement/augments.gd")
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
	if T.plant_active("--plant-load-as-foe"):
		_load.remove_from_group(Augments.WORLD_ANCHOR_GROUP)
	var at: Vector3 = _load.global_position + (_load.global_position - boss.arena.global_position).slide(Vector3.UP).normalized() * 6.0
	at.y = boss.arena.ground(at) + 1.05
	_game.player.reset_to(at, Vector3.ZERO)
	_game.player.grapple_to(_load.global_position, Vector3.UP, _load)
	_t.check("%s (premise) the hook is in a hanging load" % pilot, _game.player.kit.hooked and _game.player.kit.anchor_body == _load and not _load.is_dead())


func _relay(pilot: String) -> void:
	var ball: Vector3 = _game.player.ball_position()
	var foe: Node3D = _game.combat.spawn_enemy("chaser", ball + Vector3(4.0, 0.5, 0.0))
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
