extends SceneTree

# (a) a burst shows at once where it is called; (b) it has fallen after its time and its patch has dried later;
# (c) a third one takes over the oldest; (d) clear() ends all of them; (e) nothing is built by a burst;
# (f) no side of a face is wider than half a ball at the skirt's usual reach.

const WaterBurst := preload("res://src/presentation/water_burst.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("water_burst_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var water := WaterBurst.new()
	root.add_child(water)
	water.set_process(false)
	var built := water.find_children("*", "", true, false).size()
	t.eq("(a) nothing stands before the first", water.standing(), 0)
	water.burst(Vector3(4, 1, -3))
	t.eq("(a) one stands", water.standing(), 1)
	t.check("(a) where it was called", _shown(water) == [Vector3(4, 1, -3)], str(_shown(water)))
	var standing: Node3D = water.get_children().filter(func(b): return b.visible).front()
	var age: float = standing.get_child(0).material_override.get_shader_parameter("age")
	t.check("(a) and is already up in the first picture", age >= WaterBurst.FIRST_S and WaterBurst.FIRST_S > 0.0, str(age))
	t.check("(f) no side is wider than half a ball", TAU * 5.0 / WaterBurst.ROUND[1] <= 1.0 and 5.0 / WaterBurst.UP[1] <= 1.0)
	water._process(WaterBurst.STANDS_S + 0.1)
	t.eq("(b) it has fallen", water.standing(), 0)
	t.eq("(b) and left the floor wet", _shown(water).size(), 1)
	water._process(WaterBurst.DRIES_S)
	t.eq("(b) which dries", _shown(water).size(), 0)
	for i in 3:
		water.burst(Vector3(i * 10, 0, 0))
		water._process(0.1)
	var places := _shown(water)
	places.sort()
	t.check("(c) the third takes over the oldest", places == [Vector3(10, 0, 0), Vector3(20, 0, 0)], str(places))
	t.eq("(e) no burst builds a node", water.find_children("*", "", true, false).size(), built)
	water.clear()
	t.eq("(d) cleared", water.standing() + _shown(water).size(), 0)
	water.free()
	quit(t.verdict())


func _shown(water: Node3D) -> Array:
	return water.get_children().filter(func(b): return b.visible).map(func(b): return b.global_position)
