extends Node3D
## A bridge crane whose hook the harpoon grabs. While the ball hangs from it the motor hauls the
## bridge along its rails at `haul_mps`, and the trolley takes `share` of the equal and opposite of
## every horizontal push the line gives the ball, so a swing adds to the haul. With nobody on it the
## motor returns it to park. A row with `grab` false leaves the hook out of the harpoon's reach.

const Augments := preload("res://src/movement/augments.gd")

const HOOK_RADIUS := 2.0
const TAUT_SLACK_M := 0.6


class Hook extends AnimatableBody3D:
	var drift := Vector3.ZERO

	func anchor_point(_hit: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return drift

	func staggered() -> bool:
		return false


var hook: Hook
var speed := 0.0

var _row := {}
var _player: Node3D
var _bridge: Node3D
var _was_velocity := Vector3.ZERO
var _was_hung := false
var _idle := 0.0


func setup(row: Dictionary, player: Node3D, paint: Callable) -> void:
	_row = row
	_player = player
	var x := float(row["x"])
	var rail_y := float(row["rail_y"])
	var hook_y := float(row["hook_y"])
	var rails: Array = row["rails_x"]
	var from := float(row["travel_z"][0]) - 4.0
	var to := float(row["travel_z"][1]) + 4.0
	for rail: float in [float(rails[0]), float(rails[1])]:
		paint.call(self, Vector3(rail, rail_y + 0.9, (from + to) * 0.5), Vector3(0.8, 0.8, to - from), "plain", false)
		for end: float in [from, to]:
			paint.call(self, Vector3(rail, rail_y * 0.5 + 0.5, end), Vector3(1.6, rail_y + 0.8, 1.6), "plain", true)
	_bridge = Node3D.new()
	_bridge.name = "Bridge"
	add_child(_bridge)
	_bridge.position = Vector3(0.0, 0.0, float(row["park_z"]))
	paint.call(_bridge, Vector3((float(rails[0]) + float(rails[1])) * 0.5, rail_y, 0.0),
		Vector3(float(rails[1]) - float(rails[0]), 1.2, 3.0), "moves", false)
	paint.call(_bridge, Vector3(x, rail_y - 1.2, 0.0), Vector3(3.0, 1.4, 3.6), "moves", false)
	paint.call(_bridge, Vector3(x, (rail_y + hook_y) * 0.5 - 0.6, 0.0), Vector3(0.25, rail_y - hook_y - 1.8, 0.25), "moves", false)
	hook = Hook.new()
	hook.name = "Hook"
	hook.sync_to_physics = false
	var grab := bool(row.get("grab", true))
	hook.collision_layer = Augments.WORLD_MASK if grab else 0
	hook.collision_mask = 0
	if grab:
		hook.add_to_group(Augments.ANCHOR_GROUP)
		hook.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = HOOK_RADIUS
	shape.shape = sphere
	hook.add_child(shape)
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = HOOK_RADIUS
	mesh.height = HOOK_RADIUS * 2.0
	ball.mesh = mesh
	ball.material_override = paint.call(null, Vector3.ZERO, Vector3.ZERO, "moves", false)
	hook.add_child(ball)
	add_child(hook)
	hook.global_position = Vector3(x, hook_y, float(row["park_z"]))
	process_physics_priority = -10


## Where the trolley stands along its rails.
func travel_z() -> float:
	return hook.global_position.z


func ridden() -> bool:
	return _was_hung


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var line: Dictionary = _player.grapple_rig_state()
	var hung: bool = line["hooked"] and line["anchor_body"] == hook
	var velocity: Vector3 = _player.state.velocity
	var at := hook.global_position
	if hung:
		_idle = 0.0
		var taut: bool = _player.ball_position().distance_to(at) >= float(line["rope"]) - TAUT_SLACK_M
		if _was_hung and taut:
			speed -= (velocity.z - _was_velocity.z) * float(_row["share"])
		# Ease off before the end of the rails: a dead stop whips the hanging ball round.
		var left := maxf(0.0, float(_row["travel_z"][1]) - at.z)
		var haul := minf(float(_row.get("haul_mps", 0.0)), sqrt(2.0 * float(_row["brake"]) * left))
		speed = move_toward(speed, haul, float(_row["drag"]) * absf(speed - haul) * delta + float(_row["brake"]) * delta)
	else:
		_idle += delta
		var home := float(_row["park_z"]) - at.z
		var want := 0.0
		if _idle >= float(_row["return_s"]):
			want = clampf(home, -float(_row["return_speed"]), float(_row["return_speed"]))
		speed = move_toward(speed, want, float(_row["brake"]) * delta)
	_was_hung = hung
	_was_velocity = velocity
	var z := at.z + speed * delta
	var from := float(_row["travel_z"][0])
	var to := float(_row["travel_z"][1])
	if z <= from or z >= to:
		z = clampf(z, from, to)
		speed = 0.0
	hook.drift = Vector3(0.0, 0.0, (z - at.z) / delta)
	hook.global_position = Vector3(at.x, at.y, z)
	_bridge.position.z = z
