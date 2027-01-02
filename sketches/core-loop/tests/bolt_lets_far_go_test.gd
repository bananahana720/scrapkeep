extends SceneTree
# A bolt asks nothing of a machine far from it, and that never costs it a hit. Each edge below is the furthest place
# from the middle of one step where something still lands, and a hair further out nothing does.

const T := preload("res://tests/support/t.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")

const FAR_MACHINES := 24
const DT := 1.0 / 90.0
const STEP_M := 2.0
const HAIR := 0.02


class Counted extends EnemyBase:
	var asked := 0
	var weak: Array = []

	func is_dead() -> bool:
		asked += 1
		return super()

	func weak_points() -> Array:
		return weak


var _t := T.new("bolt_lets_far_go_test")
var _bolts: Bolts


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_bolts = Bolts.new()
	root.add_child(_bolts)
	_test_far_machines_are_not_asked()
	_test_edges()
	_bolts.free()
	EnemyBase.reset_for_tests()
	quit(_t.verdict())


func _machine(at: Vector3, radius := 1.0, half_height := 1.0) -> Counted:
	var machine := Counted.new()
	machine.radius = radius
	machine.half_height = half_height
	root.add_child(machine)
	machine.set_physics_process(false)
	machine.set_process(false)
	machine.global_position = at
	return machine


# One step of one bolt from the origin: everything it told of a hit, as [machine, part].
func _shoot(dir: Vector3, bolt_radius: float, machines: Array) -> Array:
	var hits: Array = []
	_bolts.clear()
	_bolts.on_hit = func(_bolt: Dictionary, enemy: Node3D, _point: Vector3, part: String) -> void:
		hits.append([enemy, part])
	_bolts.fire({"origin": Vector3.ZERO, "dir": dir, "speed": STEP_M / DT, "max_dist": 90.0, "damage": 10.0,
		"radius": bolt_radius, "color": Color.WHITE, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0})
	_bolts.step(DT, root.world_3d.direct_space_state, machines)
	return hits


func _test_far_machines_are_not_asked() -> void:
	var machines: Array[Counted] = []
	for i in FAR_MACHINES:
		machines.append(_machine(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / FAR_MACHINES) * (12.0 + i)))
	var near := _machine(Vector3.FORWARD * 2.0)
	machines.append(near)
	var hits := _shoot(Vector3.FORWARD, 0.25, machines)
	var asked := 0
	for i in FAR_MACHINES:
		asked += machines[i].asked
	var _far := _t.eq("far machines asked whether they are dead", asked, 0)
	var _near := _t.eq("the near machine behind them in the list is hit", hits, [[near, ""]])
	for machine in machines:
		machine.free()


func _test_edges() -> void:
	# The machine stands straight ahead, `reach` past the end of the step.
	_edge("round body", Vector3.FORWARD, 0.25, 3.0 + 0.25, _machine(Vector3.ZERO, 3.0, 1.0))
	_edge("tall body", Vector3.UP, 0.25, 4.0 + 0.25, _machine(Vector3.ZERO, 0.5, 4.0))
	_edge("thick bolt", Vector3.FORWARD, 2.5, 0.5 + 2.5, _machine(Vector3.ZERO, 0.5, 0.5))
	var wide := _machine(Vector3.ZERO, 0.5, 0.5)
	var arm: Array[AABB] = [AABB(Vector3(-0.1, -0.1, 0.0), Vector3(0.2, 0.2, 6.0))]
	var drums: Array[bool] = [false]
	wide.set_parts(arm, drums, Vector3(0.1, 0.1, 6.0).length())
	_edge("low part that reaches far out", Vector3.FORWARD, 0.25, 6.0 + Bolts.PART_EDGE, wide)
	var hung := _machine(Vector3.ZERO, 0.5, 0.5)
	hung.weak = [{"id": "vent", "at": Vector3.ZERO, "radius": 0.4}]
	_edge("weak point far from its machine", Vector3.FORWARD, 0.25, 0.4 + 0.25, hung, Vector3.RIGHT * 20.0)


func _edge(label: String, dir: Vector3, bolt_radius: float, reach: float, machine: Counted, aside := Vector3.ZERO) -> void:
	for out: float in [-HAIR, HAIR]:
		var at := dir * (STEP_M + reach + out)
		machine.global_position = at + aside
		for weak: Dictionary in machine.weak:
			weak["at"] = at
		var want: Array = [] if out > 0.0 else [[machine, "" if machine.weak.is_empty() else "vent"]]
		var _told := _t.eq("%s, a hair %s" % [label, "too far" if out > 0.0 else "inside"], _shoot(dir, bolt_radius, [machine]), want)
	machine.free()
