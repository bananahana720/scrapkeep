extends SceneTree

# The Dam Warden's steam warns in the danger light every other attack uses: an edge, bars that fill to the hit, gone with
# the hit. Its wave hurts nobody and carries none.
const T := preload("res://tests/support/t.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")


class Floor extends RefCounted:
	func height(x: float, _z: float) -> float:
		return x * 0.02


class Ball extends RefCounted:
	func shown_position() -> Vector3:
		return Vector3(40.0, 1.0, -110.0)


class Run extends RefCounted:
	var player := Ball.new()


class Fleet extends RefCounted:
	var ctx := Run.new()


class Winch extends RefCounted:
	var terrain := Floor.new()
	var home := Vector3(40.0, 0.0, -30.0)
	var fleet := Fleet.new()


class Driver extends RefCounted:
	var count := Count.new()
	var vent := Vent.new()

	func in_backwash() -> bool:
		return false


var _t := T.new("dam_ground_marks_test")
var _ground := Ground.new()
var _w := Winch.new()
var _driver := Driver.new()
var _base := Vector3(0.0, 0.0, -46.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Threat.reset_for_tests()
	root.add_child(_ground)
	_ground.position = Vector3(_w.home.x, 0.0, _w.home.z)
	_ground.build(_w, StandardMaterial3D.new(), StandardMaterial3D.new())
	await _steam()
	await _wave()
	_ground.free()
	Threat.reset_for_tests()
	quit(_t.verdict())


func _steam() -> void:
	_driver.count.time = -1.0
	_pose()
	_t.eq("nothing is marked while nothing is coming", _marks().size(), 0)
	var at := Vector3(44.0, _w.terrain.height(44.0, 0.0), -80.0)
	_driver.vent.arm(at)
	_pose()
	var marks := _marks()
	_t.eq("the steam pulse is one danger mark", marks.size(), 1)
	if marks.is_empty():
		return
	var mark = marks[0]
	_t.check("it lies where the steam comes up and is as wide", mark.center.is_equal_approx(at) and mark.radius == Vent.RADIUS)
	var light: MeshInstance3D = mark.light()
	_t.check("it is lit on the ground, with an edge", light != null and light.visible
		and is_equal_approx((light.get_instance_shader_parameter("band") as Vector4).w, GroundLight.EDGE_M))
	_driver.vent.step(Vent.WARNING * 0.6, Vector3.ZERO)
	_pose()
	_t.near("its bars run with the clock", mark.progress, 0.6, 0.01)
	_driver.vent.step(Vent.WARNING, Vector3.ZERO)
	_pose()
	await process_frame
	_t.eq("it is gone with the hit", _marks().size(), 0)


# The wave costs no health, so no red lies in the lane it is about to run down. Steam beside it still has its mark.
func _wave() -> void:
	for phase in [1, 2, 3]:
		_driver.count = Count.new()
		_driver.count.phase = phase
		for time in [0.5, Count.COUNT * 0.5, Count.COUNT - 0.1, Count.COUNT]:
			_driver.count.time = time
			_pose()
			await process_frame
			_t.eq("part %d, %.1f s into the count: the wave carries no danger mark" % [phase, time], _marks().size(), 0)


func _pose() -> void:
	_ground.pose(_w, _driver, _base)


func _marks() -> Array:
	return get_nodes_in_group(Threat.GROUP).filter(func(node): return not node.is_queued_for_deletion())
