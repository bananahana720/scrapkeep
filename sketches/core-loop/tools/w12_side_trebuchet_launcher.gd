extends "res://tools/w12_side_rig.gd"

const LAUNCHER_SPEC := {"kind": "launcher", "id": "trebuchet", "style": "trebuchet", "radius": 3.5, "floor": 30.0, "min_flight": 3.2, "charge": 4.0}
const SWING := Vector2(-0.9, 0.7)
const AIM := Vector3(0, 0, 1)
const MOUTH_LIFT := 1.0
const VIEWS := {
	"trebuchet_launcher": {"gap": 15.0, "arena": [Vector3(34, 20, 44), Vector3(0, 5, -6)], "hero": [Vector3(4.5, 7.0, 12.5), Vector3(0, 5.6, -6)]},
}
const LAYER_RANGE := {"trebuchet_launcher": [[55.0, 12.0], [30.0, 6.0]]}
const RANGE_DISTANCES := {"trebuchet_launcher": [10.0, 30.0, 80.0]}
const TOGGLE_DISTANCE := {"trebuchet_launcher": 39.0}
const FADE_DISTANCES := {"trebuchet_launcher": [40.0, 41.0, 42.0, 43.0, 44.0, 45.0, 46.0, 47.0, 48.0, 49.0, 50.0, 51.0, 52.0, 53.0, 54.0, 55.0, 56.0, 57.0, 58.0, 59.0, 60.0, 61.0, 62.0, 63.0, 64.0, 65.0, 66.0, 67.0, 68.0, 69.0, 70.0]}
const FADE2_DISTANCES := {"trebuchet_launcher": [21.0, 22.0, 23.0, 24.0, 25.0, 26.0, 27.0, 28.0, 29.0, 30.0, 31.0, 32.0, 33.0, 34.0, 35.0, 36.0, 37.0, 38.0]}

var _arms: Array[Node3D] = []


func _default_subject() -> String:
	return "trebuchet_launcher"


func _extra_args() -> Dictionary:
	return {"arm": "", "pose": "0.5625"}


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(-gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(gap, 0, 0)),
		_ball(scene_root, Vector3(-gap, 0, 0)),
	]


func _extra_side_shots(_subject: String, cam: Camera3D, today: Node3D, fresh: Node3D, _ref: Image, _heroes: Array, _balls: Array[MeshInstance3D], _view: Dictionary, out: String, tag: String) -> void:
	var poses: Array = []
	for g in [0.0, 1.0]:
		_pose(g)
		var side := Vector3(26, 7.5, -4)
		poses.append(await _shot(cam, fresh.position + side, fresh.position + Vector3(0, 5.5, -6), out.path_join("%s_pose_new_%d.png" % [tag, int(g)])))
		poses.append(await _shot(cam, today.position + side + Vector3(0, 1, 0), today.position + Vector3(0, 6.5, -6), out.path_join("%s_pose_today_%d.png" % [tag, int(g)])))
	_sheet(poses, out.path_join("%s_sheet_pose.png" % tag), 540)


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, scene_root: Node3D, gap: float) -> int:
	var old = _launcher_rig(today, LAUNCHER_SPEC, "trebuchet")
	_arms.append(old.launchers[0]["arm"])
	var code := Node3D.new()
	code.name = "fresh_code"
	code.position = Vector3(gap, 0, 0)
	scene_root.add_child(code)
	_launcher_rig(code, LAUNCHER_SPEC, "ring_and_dial_only")
	fresh.position.y = MOUTH_LIFT
	var parts := 0
	var frame: Node3D = null
	for key in ["body", "lens"]:
		var part := _glb(args[key])
		if part == null:
			return -1
		fresh.add_child(part)
		if key == "body":
			frame = part
		parts += 1
	var arm := _glb(args["arm"])
	if arm == null:
		return -1
	var pivot: Node3D = frame.find_children("socket_arm", "Node3D", true, false)[0]
	arm.position = _local(pivot, frame)
	arm.name = "arm"
	fresh.add_child(arm)
	_arms.append(arm)
	_pose(float(args["pose"]))
	print("W12_RC_ARM pivot=", arm.position, " today=", (_arms[0] as Node3D).position)
	return parts + 1


func _pose(g: float) -> void:
	for arm in _arms:
		arm.basis = Basis.looking_at(AIM.rotated(AIM.cross(Vector3.UP).normalized(), lerpf(SWING.x, SWING.y, g)), Vector3.UP)
