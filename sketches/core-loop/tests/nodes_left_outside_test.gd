# smoke: fixed-fps=60
extends SceneTree

# A node that is made and never put in the tree, or taken out and forgotten, stays in memory until the game closes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("nodes_left_outside_test")
var g


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	await process_frame
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.run.set_max_hp(999999.0)
	await _step(15)
	await _popped_plate()
	await _second_boss()
	g.free()
	quit(t.verdict())


func _step(n: int) -> void:
	for i in n:
		await physics_frame


# Roots only: what hangs on them goes with them.
func _outside() -> Array:
	return Node.get_orphan_node_ids().filter(func(id): return instance_from_id(id).get_parent() == null)


func _popped_plate() -> void:
	var ball: Vector3 = g.player.shown_position()
	var rig = g.combat.spawn_enemy("drill_crew", g.ctx.terrain.drop_point(ball.x + 12.0, ball.z, 1.5))
	await _step(5)
	var before := _outside()
	for i in 10:
		if rig.plates_popped > 0:
			break
		g.combat.strike(rig, "slam", 100.0)
		await _step(5)
	t.eq("the drill crew's plate pops", rig.plates_popped, 1)
	var left := _outside().filter(func(id): return not id in before).map(func(id): return String(instance_from_id(id).name))
	t.eq("nothing of the plate stays behind", left, [])
	rig.free()


func _second_boss() -> void:
	# The first visit may fill caches that are kept on purpose.
	await _visit()
	var before := _outside().size()
	await _visit()
	await _visit()
	t.eq("two more visits to the second boss leave no node behind", _outside().size() - before, 0)


func _visit() -> void:
	Harness.enter_world(g, 2)
	await _step(30)
	g.flow.show_title()
	await _step(30)
	g.flow.press_start()
	g.flow.choose_class(0)
	await _step(30)
