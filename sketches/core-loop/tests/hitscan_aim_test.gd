extends SceneTree

const Hitscan := preload("res://src/combat/hitscan.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("hitscan_aim_test")
var _ground := StaticBody3D.new()


func _initialize() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(16, 1, 24))
	_box(Vector3(3, 0.5, 4), Vector3(2, 1, 0.2))
	root.add_child(_ground)
	_run.call_deferred()


func _box(at: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.position = at
	collider.shape = box
	_ground.add_child(collider)


func _run() -> void:
	await physics_frame
	await physics_frame
	var space := _ground.get_world_3d().direct_space_state
	for x in [-3, 3]:
		var wrong := 0
		var ball := Vector3(x, 0.8, 9)
		var eye := Vector3(x, 4, 10)
		for i in 100:
			var point := Vector3(x, 0, -float(i) * 0.05)
			var aim := Hitscan.aim(space, eye, point - eye, ball, 30.0)
			var blocked: bool = aim.blocked
			if aim.point.distance_to(point) > 0.001 or blocked != (x == 3) or (blocked and aim.to.z < 4.0):
				wrong += 1
		_t.eq("a low wall on the same terrain blocks the cast" if x == 3 else "ground at the target is not cover", wrong, 0)
	var level := Hitscan.aim(space, Vector3(3, 3, 8), Vector3.FORWARD, Vector3(3, 0.2, 6), 20.0)
	_t.check("a clear view above the wall does not let the ball cast through it", level.blocked and level.to.z > 4.0)
	_ground.free()
	quit(_t.verdict())
