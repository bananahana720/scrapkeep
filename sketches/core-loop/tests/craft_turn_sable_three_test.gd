extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Sable's third turn, both sides, each with both first turns, on a flat floor in the real game.
# - "ride the wire": rolling along the wire speeds the ball up on its own way, beside or across it nothing
#   happens, a jump off it goes higher and further, and a live wire is quiet while it is ridden;
# - "call them home": a slam strikes every machine between the places and where it lands, once each, and
#   spends the places.
# PLANT --plant-no-turn -> [along it the ball gets faster, turn_s_pass at 60 Hz], [along it the ball gets faster, turn_s_standing at 60 Hz]: both sides are played without the turn

const SABLE := "pylon_engineer"
const STANDING := "turn_s_standing"
const PASS := "turn_s_pass"
const FENCE := "turn_s_fence"
const RIDE := "turn_s_ride"
const HOME := "turn_s_home"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_sable_three_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(SABLE)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(SABLE)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Sable is owed three turns in world 4", CraftTurns.due(SABLE, 4), 3)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for first in [STANDING, PASS]:
			await _ride(hz, first)
			await _home(hz, first)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(first: String, turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [first, FENCE, turn])
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _place(first: String, at: Vector3) -> void:
	if first == STANDING:
		_combat.poles.stand(at, Vector3.UP)
	else:
		_combat.sable.launched_from(at + Vector3.UP * 6.0)


# Rolls without a hand on the controls and returns the velocity it ends with.
func _coast(from: Vector3, way: Vector3, seconds: float) -> Vector3:
	_player.reset_to(from)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(way * 18.0)
	_player.state.velocity = way * 18.0
	await _wait(seconds)
	return _player.planar_velocity()


func _ride(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, RIDE)
	_combat.sable.reset()
	_combat.poles.fold()
	await _wait(0.1)
	_place(first, START + Vector3(0.0, -1.0, 20.0))
	_place(first, START + Vector3(0.0, -1.0, -160.0))
	var beside: Vector3 = await _coast(START + Vector3(30.0, 0.0, 0.0), Vector3.FORWARD, 1.0)
	var across: Vector3 = await _coast(START + Vector3(-3.0, 0.0, -30.0), Vector3.RIGHT, 0.3)
	_t.check("across it the ball keeps its way, %s" % named, absf(across.z) < 0.5 and across.length() < 18.5, str(across))
	var along: Vector3 = await _coast(START, Vector3.FORWARD, 1.0)
	_t.check("along it the ball gets faster, %s" % named, along.length() > beside.length() + 10.0, "%.1f beside %.1f" % [along.length(), beside.length()])
	_t.check("and is not steered, %s" % named, absf(along.x) < 0.5, str(along))
	var on := _machine(START + Vector3(2.2, -0.5, -24.0))
	await _coast(START, Vector3.FORWARD, 0.8)
	_t.eq("a ridden wire is quiet, %s" % named, on.hp, on.max_hp)
	on.remove_from_group("enemy")
	on.queue_free()
	var plain := await _jump(START + Vector3(30.0, 0.0, 0.0))
	var off := await _jump(START)
	_t.check("a jump off it goes higher, %s" % named, off > plain + 2.0, "%.1f over %.1f" % [off, plain])


func _jump(from: Vector3) -> float:
	await _coast(from, Vector3.FORWARD, 0.3)
	_source.press = {"jump_pressed": true}
	var top := -INF
	for i in roundi(1.2 * Engine.physics_ticks_per_second):
		await physics_frame
		top = maxf(top, _player.ball_position().y - START.y)
	return top


func _home(hz: int, first: String) -> void:
	var named := "%s at %d Hz" % [first, hz]
	await _take(first, HOME)
	_combat.sable.reset()
	_combat.poles.fold()
	await _wait(0.1)
	_place(first, START + Vector3(-70.0, -1.0, -40.0))
	_place(first, START + Vector3(70.0, -1.0, -40.0))
	var left := _machine(START + Vector3(-35.0, -0.5, -20.0))
	var right := _machine(START + Vector3(35.0, -0.5, -20.0))
	var off := _machine(START + Vector3(0.0, -0.5, -60.0))
	_t.eq("two places wait, %s" % named, _combat.sable.places().size(), 2)
	_player.reset_to(START + Vector3.UP * 14.0)
	await _wait(0.2)
	_source.hold = {"brake_held": true}
	await _wait(1.0)
	_source.hold = {}
	await _wait(0.2)
	_t.check("the slam strikes both ways, %s" % named, left.hp < left.max_hp and right.hp < right.max_hp)
	_t.eq("and nothing that stands elsewhere, %s" % named, off.hp, off.max_hp)
	_t.eq("the places are spent, %s" % named, _combat.sable.places().size(), 0)
	var before: float = left.hp
	_player.reset_to(START + Vector3.UP * 14.0)
	await _wait(0.2)
	_source.hold = {"brake_held": true}
	await _wait(1.0)
	_source.hold = {}
	await _wait(0.2)
	_t.eq("the next slam calls nothing, %s" % named, left.hp, before)
