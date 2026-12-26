extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Sling := preload("res://src/combat/actives/magnet_sling.gd")
const T := preload("res://tests/support/t.gd")

# The Magnet Sling drags machines over the floor to its buoy, at 60, 90 and 120 Hz. The solid parts
# of Brindle are placed once, when he is built, so a drag on them would last the whole fight: they
# stay where he is drawn.

const FLAT_SHELF := Vector3(-45.0, 15.0, 6.0)
const ID := "magnet_sling"

var _t := T.new("active_sling_test")
var _game
var _rack
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _never() -> bool:
	return false


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.0)


func _enemy(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.combat.spawn_enemy("chaser", _ground(at))
	enemy.live = _never
	enemy.max_hp = 9999.0
	enemy.hp = 9999.0
	return enemy


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _fire() -> void:
	_rack.charges = 1
	_source.press = {"active_pressed": true}
	await _sim(Sling.PULL_SECONDS + 0.2)


func _pull(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	_game.player.reset_to(_ground(FLAT_SHELF) + Vector3.UP)
	await _sim(0.1)
	var bait := _enemy(FLAT_SHELF + Vector3.RIGHT * 8.0)
	var open := _enemy(FLAT_SHELF + Vector3(8.0, 0.0, -5.0))
	await _sim(0.1)
	await _fire()
	_t.check("%d Hz a machine near the buoy is pulled in" % hz, _flat(open.global_position, bait.global_position) < 2.5,
		"%.1f m from the middle" % _flat(open.global_position, bait.global_position))
	for enemy in [bait, open]:
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	await _sim(0.1)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	Harness.start_run(_game)
	await _sim(0.4)
	_rack = _game.combat.actives
	_t.check("the sling racks", _rack.rack(ID))
	for hz in [60, 90, 120]:
		await _pull(hz)
	Engine.physics_ticks_per_second = 60
	await _brindle()
	_game.free()
	quit(_t.verdict())


func _brindle() -> void:
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	await _sim(0.2)
	var boss = _game.boss
	for phase in [1, 2]:
		boss.jump_to_phase(phase)
		await _sim(0.3)
		var parts: Array = [boss.ship.hull] + (boss.ship.caps if phase == 2 else [])
		var places: Array = parts.map(func(part): return part.position)
		for part in parts:
			var beside: Vector3 = part.global_position + boss.ship.global_basis.x * 9.0
			Harness.put_ball(_game, Vector3(beside.x, boss.arena.ground(beside) + 1.0, beside.z))
			await _fire()
			_rack.rack(ID)
		var off := 0.0
		for i in parts.size():
			off = maxf(off, parts[i].position.distance_to(places[i]))
		_t.check("phase %d Brindle's solid parts stay where he is drawn" % phase, off < 0.01, "%.1f m off" % off)
