extends SceneTree
# guards: src/movement/exception_hold.gd _set_beside
# guards: src/boss/safe_return.gd place_beside

# PLANT --plant-no-search -> [60: beside a thick wall the ball is set down where there is room]
# PLANT --plant-no-search -> [60: beside an edge the ball is set down where there is room]

# A ball that is still inside a machine when its time to get clear is up is set down beside it: not in a wall, not behind one,
# not over a drop, whichever way it points out of the machine.

const ExceptionHold := preload("res://src/movement/exception_hold.gd")
const SafeReturn := preload("res://src/boss/safe_return.gd")
const Game := preload("res://src/game.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const HEADINGS := 24
const MIDDLE_Y := 1.5
# The machine's hull, and an arm that stands out to one side.
const HULL_R := 1.5
const ARM := Vector3(3.0, 1.0, 0.8)
const ARM_AT := Vector3(3.0, 0.0, 0.0)
# The near face of the wall and the edge of the floor, from the machine's middle.
const BESIDE_M := 2.6


class Ball:
	extends RigidBody3D

	func teleport(to: Vector3, _velocity: Vector3) -> void:
		global_position = to


var _t := T.new("set_down_beside_test")
var _room: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	for rate: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		await _case("%d: on open ground" % rate, [_floor()], 0.0)
		await _case("%d: beside a thick wall" % rate, [_floor(), _wall(12.0)], 0.0)
		await _case("%d: beside a thin wall" % rate, [_floor(), _wall(0.5)], 0.0)
		await _case("%d: beside an edge" % rate, [_ledge()], 0.0)
		await _case("%d: between a wall and an edge" % rate, [_ledge(), _wall(12.0, PI)], 0.0)
		await _case("%d: in the air beside a wall" % rate, [_wall(12.0)], 30.0)
	Engine.physics_ticks_per_second = usual
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	var hold: ExceptionHold = game.player.exceptions
	var _ok := _t.check("the game gives its ball the search", hold.finds_place.is_valid())
	game.free()
	quit(_t.verdict())


func _case(label: String, blocks: Array, up: float) -> void:
	_room = Node3D.new()
	root.add_child(_room)
	for row: Array in blocks:
		_room.add_child(_solid(StaticBody3D.new(), 1, row[1], row[0] + Vector3.UP * up))
	var hull := CylinderShape3D.new()
	hull.radius = HULL_R
	hull.height = 2.0
	var machine: CharacterBody3D = _solid(CharacterBody3D.new(), 4, hull, Vector3.UP * (MIDDLE_Y + up))
	var arm := CollisionShape3D.new()
	var bar := BoxShape3D.new()
	bar.size = ARM
	arm.shape = bar
	arm.position = ARM_AT
	machine.add_child(arm)
	_room.add_child(machine)
	var ball: Ball = _solid(Ball.new(), 2, _sphere(Tuning.RADIUS), Vector3.ZERO)
	ball.freeze = true
	_room.add_child(ball)
	var wrong := []
	var far := 0.0
	for turned: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		machine.rotation.y = turned
		for i in 2:
			await physics_frame
		for k in HEADINGS:
			var from := machine.global_position + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / HEADINGS) * 0.7
			ball.global_position = from
			var hold := ExceptionHold.new(ball, Tuning.RADIUS)
			if not T.plant_active("--plant-no-search"):
				hold.finds_place = SafeReturn.place_beside
			hold.hold(machine)
			hold.release(machine)
			hold.step(ExceptionHold.FALLBACK)
			var fault := _fault(from, ball.global_position, up == 0.0)
			far = maxf(far, from.distance_to(ball.global_position))
			if fault != "":
				wrong.append("arm %d, out %d deg: %s at %s" % [rad_to_deg(turned), roundi(k * 360.0 / HEADINGS), fault, ball.global_position.snappedf(0.1)])
	var _ok := _t.check(label + " the ball is set down where there is room", wrong.is_empty() and far < 12.0,
		"%d wrong, farthest %.1f m. %s" % [wrong.size(), far, "; ".join(wrong.slice(0, 3))])
	_room.free()


func _fault(from: Vector3, at: Vector3, floored: bool) -> String:
	var space := root.world_3d.direct_space_state
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = _sphere(Tuning.RADIUS)
	room.transform.origin = at
	room.collision_mask = 1 | 4
	if not space.intersect_shape(room).is_empty():
		return "in something solid"
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, at, 1)).is_empty():
		return "behind a wall"
	if floored and space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 4.0, 1)).is_empty():
		return "over the drop"
	return ""


func _floor() -> Array:
	return [Vector3(0.0, -0.5, 0.0), _box(Vector3(80.0, 1.0, 80.0))]


# A floor that ends BESIDE_M in front of the machine.
func _ledge() -> Array:
	return [Vector3(0.0, -0.5, 40.0 - BESIDE_M), _box(Vector3(80.0, 1.0, 80.0))]


func _wall(thick: float, turned := 0.0) -> Array:
	return [Vector3(0.0, 4.0, -BESIDE_M - thick * 0.5).rotated(Vector3.UP, turned), _box(Vector3(60.0, 10.0, thick))]


func _box(size: Vector3) -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = size
	return box


func _sphere(radius: float) -> SphereShape3D:
	var ball := SphereShape3D.new()
	ball.radius = radius
	return ball


func _solid(body: PhysicsBody3D, layer: int, shape: Shape3D, at: Vector3) -> PhysicsBody3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	body.collision_layer = layer
	body.position = at
	return body
