extends "res://tools/w12_side_rig.gd"

const Bay := preload("res://src/world/bay.gd")

const MHB_LIFT := 8.0
const VIEWS := {
	"moss_hover_barge": {"gap": 38.0, "arena": [Vector3(0, 70, 170), Vector3(0, 6, 0)], "hero": [Vector3(46, 34, 40), Vector3(0, 7, 0)]},
}
const LAYER_RANGE := {"moss_hover_barge": [[130.0, 15.0], [95.0, 10.0]]}
const RANGE_DISTANCES := {"moss_hover_barge": [40.0, 80.0, 180.0]}
const TOGGLE_DISTANCE := {"moss_hover_barge": 112.0}
const FADE_DISTANCES := {"moss_hover_barge": [124.0, 125.0, 126.0, 127.0, 128.0, 129.0, 130.0, 131.0, 132.0, 133.0, 134.0, 135.0, 136.0, 137.0, 138.0, 139.0, 140.0, 141.0, 142.0, 143.0, 144.0, 145.0, 146.0, 147.0, 148.0, 149.0]}


func _default_subject() -> String:
	return "moss_hover_barge"


func _slots_on_today(_subject: String) -> bool:
	return false


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap + 4.0, MHB_LIFT, 0.0)),
		_ball(scene_root, Vector3(-gap + 4.0, MHB_LIFT, 0.0)),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	today.position.y = MHB_LIFT
	fresh.position.y = MHB_LIFT
	var hidden := 0
	for side: Node3D in [today, fresh]:
		var bay := Bay.new()
		side.add_child(bay)
		bay.setup(26.0, 14.0)
		bay.set_process(false)
		bay.set_physics_process(false)
		var barge: Node3D = bay.find_child("Barge", false, false)
		barge.transform = Transform3D.IDENTITY
		barge.visible = true
		if side == today:
			continue
		for view in barge.get_children():
			if view is MeshInstance3D and ((view.mesh is BoxMesh and (view.mesh as BoxMesh).size.x > 50.0)
					or (view.mesh is CylinderMesh and view.position.y < -3.0)):
				view.visible = false
				hidden += 1
		if _add_glbs(barge, args, ["body", "lens"]) < 0:
			return -1
	print("W12_MHB hidden_code_meshes=", hidden)
	return hidden
