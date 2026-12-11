extends SceneTree

const Chaser := preload("res://src/combat/chaser.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const T := preload("res://tests/support/t.gd")


func _slots(world: Node3D, count: int) -> Array:
	var slots := []
	for i in count:
		var unit := Chaser.new()
		world.add_child(unit)
		unit.setup(null, null, world, Callable(), 1.0)
		slots.append(unit.lod_slot_id())
		unit.free()
	return slots


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("encounter_slots_test")
	var left := Node3D.new()
	var right := Node3D.new()
	root.add_child(left)
	root.add_child(right)
	var first := HordePool.new()
	var second := HordePool.new()
	first.setup(left)
	second.setup(right)
	var a := _slots(left, 3)
	var b := _slots(right, 5)
	a.append_array(_slots(left, 2))
	t.check("parallel fights produce the same slot order", a == b, "%s vs %s" % [a, b])
	t.check("successive spawns occupy distinct scheduling slots", a == [1, 2, 3, 4, 5], str(a))
	first.clear()
	t.check("clearing a fight restarts its sequence", _slots(left, 5) == b)
	t.check("clearing one arena leaves its neighbour alone", _slots(right, 1) == [6])
	first.detach()
	second.detach()
	left.free()
	right.free()
	quit(t.verdict())
