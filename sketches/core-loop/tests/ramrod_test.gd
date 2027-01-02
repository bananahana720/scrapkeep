extends SceneTree
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# Ramrod: a hard hit of the ball loads one heavy round, a fresh pull fires it down the line of aim, whatever gun it is,
# and nothing else about the gun or the ball changes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("ramrod_test")
var _game: Game
var _source := Intent.Scripted.new()
var _base := Vector3.ZERO
var _it: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = int(AppShell.flag_value("--hz=", "90", true))
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(int(AppShell.flag_value("--pilot=", "0", true)))
	await _ticks(8)
	_game.ctx.calm = true
	var at: Vector3 = _game.player.ball_position()
	_base = _game.ctx.terrain.drop_point(at.x, at.z, 1.1)
	_game.player.reset_to(_base)
	await _seconds(1.0)
	_game.run.add_part("ramrod", "test")
	_game.build.recompute()
	_it = _game.build.rules.item("ramrod")
	_loading()
	await _slug()
	await _pull()
	await _with_the_others()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _loading() -> void:
	var events: Object = _game.events
	events.bumped.emit(_base, Vector3.RIGHT, 6.0)
	_t.check("load: a soft touch loads nothing", not _it.loaded(), "")
	for way: String in ["wall", "ram", "slam", "fall"]:
		_it.forget()
		match way:
			"wall":
				events.bumped.emit(_base, Vector3.RIGHT, 20.0)
			"ram":
				events.enemy_struck.emit(null, "ram", 20.0)
			"slam":
				events.slammed.emit(_base, 1.0, 1.0)
			"fall":
				events.landed.emit(20.0)
		_t.check("load: a hard %s loads it" % way, _it.loaded(), "")
	_it.forget()
	events.enemy_struck.emit(null, "shot", 40.0)
	_t.check("load: a shot does not load itself", not _it.loaded(), "")


func _slug() -> void:
	var way := _aim()
	var row := _row(way, 4)
	await _seconds(0.5)
	_stand(row)
	_it.load_round(20.0)
	_t.check("slug: it is hot at once", _it.hot(), "")
	var before: Vector3 = _game.player.state.velocity
	_it.fire()
	_t.eq("slug: the ball feels nothing of it", _game.player.state.velocity, before)
	# The camera looks past the ball along the shot, so a streak out of the ball's middle hides behind the ball.
	var line: Node3D = _it._streaks[0]
	var mouth: Vector3 = line.global_position - line.global_basis.y * 0.5
	var eye: Vector3 = _game.ctx.aim_origin()
	var beside := mouth.distance_to(Geometry3D.get_closest_point_to_segment_uncapped(mouth, eye, _game.player.ball_position()))
	_t.check("slug: its streak begins beside the ball, in sight", beside > 1.0, "%.2f m" % beside)
	var hit := _hurt(row)
	_t.eq("slug: fired at once it goes through three", hit.size(), int(_it.p("through")) + 1)
	var strong: float = hit.values().max() if not hit.is_empty() else 0.0
	await _ticks(3)
	_t.check("slug: it throws a light machine along", row[0].velocity.dot(way) > 10.0, "%.1f m/s" % row[0].velocity.dot(way))
	_t.check("slug: one round, one shot", not _it.loaded(), "")
	await _seconds(1.0)
	_stand(row)
	_it.load_round(20.0)
	await _seconds(_it.p("hot_seconds") + 0.1)
	_stand(row)
	_it.fire()
	hit = _hurt(row)
	_t.eq("slug: later it goes through two", hit.size(), int(_it.p("through")))
	var late: float = hit.values().max() if not hit.is_empty() else 0.0
	_t.check("slug: and hits less hard", late < strong * 0.75, "%.0f after %.0f" % [late, strong])
	_stand(row)
	_it.load_round(40.0)
	await _seconds(_it.p("hot_seconds") + 0.1)
	_stand(row)
	_it.fire()
	hit = _hurt(row)
	_t.check("slug: a faster ram hits harder", not hit.is_empty() and hit.values().max() > late * 1.2, "")
	_it.load_round(20.0)
	await _seconds(_it.p("seconds") + 0.1)
	_t.check("slug: it drops out again after its time", not _it.loaded(), "")
	for enemy: Node3D in row:
		enemy.queue_free()
	await _ticks(2)


# The finger: held down since before the ram it does not waste the round.
func _pull() -> void:
	_source.hold["fire_held"] = true
	await _seconds(0.3)
	_it.load_round(30.0)
	await _seconds(0.4)
	_t.check("pull: a finger that is down already does not fire it", _it.loaded(), "")
	_source.hold["fire_held"] = false
	await _seconds(1.5)
	_it.load_round(30.0)
	var fired := await _shoot()
	_t.check("pull: a fresh pull fires it with the gun in hand", fired, "")


func _with_the_others() -> void:
	for id: String in ["the_pot", "wrong_way_down"]:
		_game.run.add_part(id, "test")
	_game.build.recompute()
	var pot: Node3D = _game.build.rules.item("the_pot")
	var wall: Node3D = _game.build.rules.item("wrong_way_down")
	var way := _aim()
	pot.take(_line_point(6.0), 500)
	pot.global_position = _line_point(6.0)
	_it.load_round(30.0)
	_it.fire()
	_t.check("both: it punts the boulder", pot.speed.dot(way) > 20.0, "%.1f m/s" % pot.speed.dot(way))
	_t.eq("both: and breaks no hoop", pot.hoops, int(pot.p("hoops")))
	pot.forget()
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 14, 2)
	shape.shape = box
	block.add_child(shape)
	_game.ctx.root.add_child(block)
	block.global_transform = Transform3D(Basis.looking_at(Vector3(way.x, 0, way.z).normalized()), _game.player.ball_position() + way * 14.0)
	await _ticks(3)
	_it.load_round(30.0)
	_it.fire()
	_t.eq("both: the wall it hits is down", wall.swings(), 1)
	block.free()
	for id: String in ["the_pot", "wrong_way_down", "ramrod"]:
		_game.run.parts.erase(id)
	_game.build.recompute()
	_t.check("both: taken off, nothing is left on the ball", _game.player.pod_mount().get_children().all(func(node: Node) -> bool: return node.is_queued_for_deletion() or not node.name.contains("Ramrod")), "")


func _shoot() -> bool:
	_source.press["fire_pressed"] = true
	_source.hold["fire_held"] = true
	await _seconds(0.3)
	_source.hold["fire_held"] = false
	if not _it.loaded():
		return true
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if not _it.loaded():
			return true
	return false


func _aim() -> Vector3:
	return (_game.ctx.aim_forward() as Vector3).slide(Vector3.UP).normalized()


func _row(way: Vector3, count: int) -> Array[Node3D]:
	var row: Array[Node3D] = []
	for i in count:
		var at := _base + way * (6.0 + 4.0 * i)
		row.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5)))
	return row


# On the very line of aim, whole again.
func _stand(row: Array[Node3D]) -> void:
	for enemy: Node3D in row:
		enemy.hp = 9999.0
		enemy.global_position = _base + Vector3.DOWN * 500.0
	for i in row.size():
		row[i].global_position = _line_point(3.0 + 2.5 * i)


func _line_point(out: float) -> Vector3:
	var ball: Vector3 = _game.player.ball_position()
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	return ball + (Hitscan.aim(space, _game.ctx.aim_origin(), _game.ctx.aim_forward(), ball, 50.0)["point"] - ball).normalized() * out


func _hurt(row: Array[Node3D]) -> Dictionary:
	var hit := {}
	for i in row.size():
		if row[i].hp < 9999.0:
			hit[i] = 9999.0 - row[i].hp
	return hit


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(count: float) -> void:
	await _ticks(ceili(count * Engine.physics_ticks_per_second))
