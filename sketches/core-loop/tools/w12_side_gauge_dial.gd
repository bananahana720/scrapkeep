extends "res://tools/w12_side_rig.gd"

const VIEWS := {
	"gauge_dial": {"gap": 5.0, "arena": [Vector3(0, 9, 30), Vector3(0, 2.0, 0)], "hero": [Vector3(-1.7, 3.1, 5.0), Vector3(0, 2.4, 0)]},
}
const LAYER_RANGE := {"gauge_dial": [[32.0, 7.0], [18.0, 3.0]]}
const RANGE_DISTANCES := {"gauge_dial": [8.0, 20.0, 45.0]}
const TOGGLE_DISTANCE := {"gauge_dial": 24.0}
const FADE_DISTANCES := {"gauge_dial": [31.0, 32.0, 33.0, 34.0, 35.0, 36.0, 37.0, 38.0, 39.0, 40.0]}


func _default_subject() -> String:
	return "gauge_dial"


func _extra_args() -> Dictionary:
	return {"bezel": "", "face": "", "needle": "", "gauge": "0.667", "range_off": ""}


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	var side_ball := Vector3(2.6, 0, 1.2)
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap, 0, 0) + side_ball),
		_ball(scene_root, Vector3(-gap, 0, 0) + side_ball),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var old = _contraptions(today, [])
	var old_needle: MeshInstance3D = old._dial(Vector3.ZERO)
	Contraptions._needle(old_needle, float(args["gauge"]))
	var stand := _glb(args["body"])
	if stand == null:
		return -1
	fresh.add_child(stand)
	if _add_glbs(fresh, args, ["bezel", "face"]) < 0:
		return -1
	var sockets := 0
	for socket: Node3D in stand.find_children("socket_needle", "Node3D", true, false):
		var needle := _glb(args["needle"])
		if needle == null:
			return -1
		needle.name = "needle"
		needle.position = _local(socket, stand)
		needle.rotation.z = old_needle.rotation.z
		fresh.add_child(needle)
		sockets += 1
		print("W12_GD_NEEDLE socket_needle=", needle.position, " rotation.z=", needle.rotation.z, " today_at=", old_needle.position)
	return sockets
