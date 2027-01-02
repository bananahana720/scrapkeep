extends SceneTree
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# A ball at rest in the first park, no machines but those a test sets there, and a hand on the rule-breaking items.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const T := preload("res://tests/support/t.gd")

var _t: T
var _game: Game
var _source := Intent.Scripted.new()
var _base := Vector3.ZERO


func _stand(suite: String) -> void:
	_t = T.new(suite)
	Engine.physics_ticks_per_second = int(AppShell.flag_value("--hz=", "90", true))
	_game = Game.new()
	_game.test_mode = true
	if _game.table == "":
		_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(8)
	_game.ctx.calm = true
	# The run begins with a drop from high up: put the ball down first.
	var at: Vector3 = _game.player.ball_position()
	_base = _game.ctx.terrain.drop_point(at.x, at.z, 1.1)
	_game.player.reset_to(_base)
	await _seconds(0.5)


func _close() -> void:
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _hold(id: String) -> Node3D:
	_game.run.add_part(id, "test")
	_game.build.recompute()
	return _game.build.rules.item(id)


func _drop(id: String) -> void:
	_game.run.parts.erase(id)
	_game.build.recompute()


func _lying() -> int:
	var sum := 0
	for piece: Array in _game.build.scrap.lying():
		if piece[0] != "plate":
			sum += int(piece[4])
	return sum


func _slam() -> void:
	var slams := [0]
	var count := func(_at: Vector3, _s: float, _f: float) -> void: slams[0] += 1
	_game.events.slammed.connect(count)
	_source.hold["brake_held"] = true
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if slams[0] > 0:
			break
	_source.hold["brake_held"] = false
	_game.events.slammed.disconnect(count)


func _still() -> void:
	_game.player.reset_to(_base)
	await _seconds(1.2)


static func _flat(speed: Vector3) -> Vector3:
	return Vector3(speed.x, 0.0, speed.z)


func _crowd(count: int, out: float, middle := Vector3.ZERO) -> Array[Node3D]:
	var pack: Array[Node3D] = []
	for i in count:
		var turn := TAU * i / count
		var at := _base + middle + Vector3(cos(turn), 0, sin(turn)) * out
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5)))
	return pack


func _block(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 12, 2)
	shape.shape = box
	body.add_child(shape)
	_game.ctx.root.add_child(body)
	body.global_position = at
	return body


func _clear(pack: Array[Node3D]) -> void:
	for enemy in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()


# A machine let go inside the ball is only given back once it is clear of it.
func _none_held(pack: Array[Node3D]) -> bool:
	await _seconds(2.0)
	return pack.all(func(enemy: Variant) -> bool: return not is_instance_valid(enemy) or not _game.player.exceptions.holding(enemy))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(count: float) -> void:
	await _ticks(ceili(count * Engine.physics_ticks_per_second))
