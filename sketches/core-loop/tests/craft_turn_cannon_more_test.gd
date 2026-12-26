extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# The Cannon's later turns, every side, on a flat floor in the real game at 60, 90 and 120 Hz.
# - "both ways": a shot also hits what stands behind;
# - "kick and shoot": the shot after a recoil hits about double, only that one, and not when it waits too long;
# - "line them up": three in the lane are each hit harder than one alone;
# - "kick again": a recoil that hits is ready at once, one that misses is not;
# - "twice over": a shot strikes its place a second time, a moment later;
# - "clear the way": the recoil strikes ahead and no longer behind.
# Plant: --plant-no-turn plays every side without the turn.

const CANNON := "remembered_cannon"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_cannon_more_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()
# What the gun and the recoil did to each machine. The starting kit now and then adds a blow of its own.
var _dealt := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(CANNON)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(CANNON)
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, force: float):
		if kind == "cannon":
			_dealt[enemy.get_instance_id()] = _hurt(enemy) + force)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("The Cannon is owed three turns in world 4", CraftTurns.due(CANNON, 4), 3)
	_t.eq("and a fourth at the last door", CraftTurns.due(CANNON, 4, CraftTurns.ROWS, true), 4)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _both_ways(hz)
		await _kick_and_shoot(hz)
		await _row(hz)
		await _again(hz)
		await _twice(hz)
		await _ahead(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The turns come in order, so those before the wanted one are taken too: standing still they only shorten the lane, make
# it narrower and halve the recoil. "" takes the first one alone.
func _take(turn: String) -> void:
	var turns := ["turn_c_kick"]
	for number in range(2, 5):
		if turn == "" or CraftTurns.pair(CANNON, number - 1).any(func(side): return side["id"] == turn):
			break
		var wanted: bool = CraftTurns.pair(CANNON, number).any(func(side): return side["id"] == turn)
		turns.append(turn if wanted else {2: "turn_c_back", 3: "turn_c_again"}[number])
	if T.plant_active("--plant-no-turn") and turn != "":
		turns.pop_back()
	_player.tree.restore_turns(turns)
	await _clear()


func _clear() -> void:
	_source.hold = {}
	await _wait(0.9)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_combat.cannon_turns.reset()
	_player.chain.reset()
	_player.abilities.refill()


func _machine(at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy("chaser", at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _hurt(enemy: Node3D) -> float:
	return _dealt.get(enemy.get_instance_id(), 0.0)


func _stand() -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await _wait(0.3)
	_player.reset_to(START)


func _shoot() -> void:
	var before: int = _combat.volleys
	_source.press = {"fire_pressed": true, "fire_held": true}
	for i in roundi(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		if _combat.volleys > before:
			return


func _kick() -> void:
	_source.hold = {"movement_held": true}
	_source.press = {"movement_pressed": true}
	await _wait(0.05)
	_source.hold = {}


func _both_ways(hz: int) -> void:
	await _take("turn_c_back")
	await _stand()
	var front := _machine(START + Vector3(0.0, -0.5, -5.0))
	var back := _machine(START + Vector3(0.0, -0.5, 5.0))
	var side := _machine(START + Vector3(14.0, -0.5, 0.0))
	await _shoot()
	await _wait(0.5)
	_t.check("the shot hits in front at %d Hz" % hz, _hurt(front) > 0.0)
	_t.check("and behind, as hard, at %d Hz" % hz, is_equal_approx(_hurt(back), _hurt(front)), "%.1f and %.1f" % [_hurt(front), _hurt(back)])
	_t.eq("and not beside at %d Hz" % hz, _hurt(side), 0.0)


# What one shot does to a machine ahead, after a recoil this many seconds ago, or none.
func _shot_after(kick_ago: float) -> float:
	await _clear()
	await _stand()
	if kick_ago >= 0.0:
		await _kick()
		await _wait(kick_ago)
		_player.reset_to(START)
		await physics_frame
	var target := _machine(START + Vector3(0.0, -0.5, -5.0))
	await _shoot()
	await _wait(0.4)
	return _hurt(target)


func _kick_and_shoot(hz: int) -> void:
	await _take("")
	var plain := await _shot_after(-1.0)
	await _take("turn_c_breech")
	var cold := await _shot_after(-1.0)
	var kicked := await _shot_after(0.2)
	var late := await _shot_after(2.2)
	_t.check("the shot after a recoil hits far harder at %d Hz" % hz, kicked > plain * 1.6, "%.1f over %.1f" % [kicked, plain])
	_t.check("one without a recoil a little less at %d Hz" % hz, cold < plain and cold > plain * 0.6, "%.1f under %.1f" % [cold, plain])
	_t.near("and so does one that waited too long at %d Hz" % hz, late, cold, 0.5)


func _row_of(count: int) -> float:
	await _clear()
	await _stand()
	var first := _machine(START + Vector3(0.0, -0.5, -3.0))
	for i in count - 1:
		_machine(START + Vector3(0.0, -0.5, -4.6 - 1.6 * i))
	await _shoot()
	await _wait(0.4)
	return _hurt(first)


func _row(hz: int) -> void:
	await _take("turn_c_row")
	var one := await _row_of(1)
	var three := await _row_of(3)
	_t.check("three in a row are hit harder than one at %d Hz" % hz, three > one * 1.6, "%.1f over %.1f" % [three, one])


func _kick_ready_after(target_at: Vector3) -> Array:
	await _clear()
	await _stand()
	var target := _machine(target_at)
	var had: int = _player.abilities.slot(AbilityState.MOVEMENT).charges
	await _kick()
	await _wait(0.5)
	return [_player.abilities.slot(AbilityState.MOVEMENT).charges == had, _hurt(target)]


func _again(hz: int) -> void:
	await _take("turn_c_again")
	var hit := await _kick_ready_after(START + Vector3(0.0, -0.5, 8.0))
	var miss := await _kick_ready_after(START + Vector3(0.0, -0.5, -40.0))
	_t.check("a recoil that hits is ready again at %d Hz" % hz, hit[0] and hit[1] > 0.0, str(hit))
	_t.check("one that misses is not at %d Hz" % hz, not miss[0] and miss[1] == 0.0, str(miss))


func _twice(hz: int) -> void:
	await _take("turn_c_twice")
	await _stand()
	var target := _machine(START + Vector3(0.0, -0.5, -5.0))
	await _shoot()
	await _wait(0.3)
	var once := _hurt(target)
	target.global_position = START + Vector3(0.0, -0.5, -5.0)
	await _wait(0.6)
	_t.check("the shot strikes at %d Hz" % hz, once > 0.0)
	_t.check("and a second time at %d Hz" % hz, _hurt(target) > once * 1.8, "%.1f then %.1f" % [once, _hurt(target)])
	await _wait(1.0)
	_t.eq("and no third at %d Hz" % hz, _combat.cannon_turns.echoes(), 0)


func _ahead(hz: int) -> void:
	await _take("turn_c_ahead")
	await _stand()
	var ahead := _machine(START + Vector3(1.8, -0.5, -20.0))
	var behind := _machine(START + Vector3(0.0, -0.5, 8.0))
	await _kick()
	var fast: float = _player.planar_velocity().length()
	await _wait(0.3)
	_t.check("the recoil clears the way ahead at %d Hz" % hz, _hurt(ahead) > 0.0)
	_t.eq("and leaves what is behind at %d Hz" % hz, _hurt(behind), 0.0)
	_t.check("and still throws the ball at %d Hz" % hz, fast > 15.0, "%.1f" % fast)
