extends SceneTree

const Plate := preload("res://src/boss/mind_plate_off.gd")
const T := preload("res://tests/support/t.gd")


class Room:
	extends Node3D
	var asked := 0

	func surface(_x: float, _z: float) -> float:
		asked += 1
		return 0.0


var _t := T.new("mind_plate_room_gone_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room := Room.new()
	root.add_child(room)
	var piece := MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	root.add_child(piece)
	var plate := Plate.new()
	root.add_child(plate)
	plate.ground = room.surface
	plate.throw(piece, Vector3.UP * 4.0, Vector3.RIGHT)
	for _tick in 3:
		await physics_frame
	_t.check("the plate flies over the room's floor", is_instance_valid(plate) and room.asked > 0)
	room.free()
	for _tick in 3:
		await physics_frame
	_t.check("a plate still in the air goes with the room", not is_instance_valid(plate))
	piece.free()
	quit(_t.verdict())
