extends "res://tools/w12_side_rig.gd"

const VALVE_HUB := 1.6
const VALVE_SMASH_YAW := 0.8
const VIEWS := {
	"valve_wheel": {"gap": 8.0, "arena": [Vector3(0, 9, 30), Vector3(0, 1.5, 0)], "hero": [Vector3(5.6, 3.4, 4.6), Vector3(0, 1.3, -0.8)], "rear": [Vector3(5.2, 3.0, -6.4), Vector3(0, 1.2, -1.0)]},
}
const LAYER_RANGE := {"valve_wheel": [[32.0, 4.0], [18.0, 3.0]]}
const RANGE_DISTANCES := {"valve_wheel": [8.0, 20.0, 45.0]}
const TOGGLE_DISTANCE := {"valve_wheel": 24.0}
const FADE_DISTANCES := {"valve_wheel": [31.0, 32.0, 33.0, 34.0, 35.0, 36.0, 37.0]}


func _default_subject() -> String:
	return "valve_wheel"


func _extra_args() -> Dictionary:
	return {"band": "", "detail1m": "", "detail2m": "", "smashed": ""}


func _transform_layer_piece(_subject: String, part: String, key: String, piece: Node3D, args: Dictionary) -> Node3D:
	if part != key:
		return piece
	var wrapped := _on_wheel(piece, args)
	wrapped.name = key
	return wrapped


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	var side_ball := Vector3(-3.5, 0, 2.5)
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap, 0, 0) + side_ball),
		_ball(scene_root, Vector3(-gap, 0, 0) + side_ball),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var spec := {"kind": "valve", "id": "rig_valve", "at": Vector2.ZERO, "vent": null,
		"door": {"at": Vector2(0, 400), "size": Vector3(10, 5, 1), "turn": 0.0}}
	var old = _contraptions(today, [spec])
	var mount := _glb(args["body"])
	if mount == null:
		return -1
	fresh.add_child(mount)
	var hub := 0
	for socket: Node3D in mount.find_children("socket_hub", "Node3D", true, false):
		print("W12_VW_SOCKET socket_hub=", _local(socket, mount))
		hub += 1
	var wheel := _glb(args["wheel"])
	if wheel == null:
		return -1
	var node := _on_wheel(wheel, args)
	node.name = "wheel_node"
	fresh.add_child(node)
	if args["band"] != "":
		var band := _glb(args["band"])
		if band == null:
			return -1
		node.add_child(band)
	if args["smashed"] != "":
		(old.valves[0]["wheel"] as Node3D).rotation.z = VALVE_SMASH_YAW
		print("W12_VW_SMASHED today and new wheel rotation.z=", VALVE_SMASH_YAW)
	print("W12_VW_TODAY wheel_at=", old.valves[0]["at"], " rot=", (old.valves[0]["wheel"] as Node3D).rotation)
	return hub


func _on_wheel(piece: Node3D, args: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3.UP * VALVE_HUB
	node.rotation.x = PI * 0.5
	if args["smashed"] != "":
		node.rotation.z = VALVE_SMASH_YAW
	node.add_child(piece)
	return node
