extends "res://tools/w12_side_rig.gd"

const LIFT_SPEC := {"kind": "lift", "id": "lift_west", "radius": 4.5, "rise": 13.0, "charge": 3.2, "offset": 0.0}
const EXTENSION := 0.5
const VIEWS := {
	"lift_platform": {"gap": 18.0, "arena": [Vector3(0, 18, 60), Vector3(0, 4, 0)], "hero": [Vector3(-17, 7.0, 15), Vector3(-5.5, 3.4, 1.0)]},
}
const LAYER_RANGE := {"lift_platform": [[50.0, 12.0], [26.0, 6.0]]}
const RANGE_DISTANCES := {"lift_platform": [10.0, 30.0, 75.0]}
const TOGGLE_DISTANCE := {"lift_platform": 35.0}
const FADE_DISTANCES := {"lift_platform": [35.0, 36.0, 37.0, 38.0, 39.0, 40.0, 41.0, 42.0, 43.0, 44.0, 45.0, 46.0, 47.0, 48.0, 49.0, 50.0, 51.0, 52.0, 53.0, 54.0, 55.0, 56.0, 57.0, 58.0, 59.0, 60.0, 61.0, 62.0, 63.0, 64.0, 65.0]}
const FADE2_DISTANCES := {"lift_platform": [17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 23.0, 24.0, 25.0, 26.0, 27.0, 28.0, 29.0, 30.0, 31.0, 32.0, 33.0, 34.0]}


func _default_subject() -> String:
	return "lift_platform"


func _extra_args() -> Dictionary:
	return {"pump": ""}


func _deck_y() -> float:
	return -0.45 + float(LIFT_SPEC["rise"]) * EXTENSION


func _place_balls(_subject: String, scene_root: Node3D, fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, fresh.position + Vector3(1.5, _deck_y() + 0.5, 1.5)),
		_ball(scene_root, Vector3(gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(-gap + 4.0, 0, 6.0)),
	]


func _lift(parent: Node3D) -> Dictionary:
	var spec: Dictionary = LIFT_SPEC.duplicate()
	spec["at"] = Vector2.ZERO
	var c = _contraptions(parent, [spec])
	var l: Dictionary = c.lifts[0]
	(l["body"] as Node3D).position = Vector3(0, _deck_y(), 0)
	return l


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, scene_root: Node3D, gap: float) -> int:
	_lift(today)
	var code := Node3D.new()
	code.name = "fresh_code"
	code.position = Vector3(gap, 0, 0)
	scene_root.add_child(code)
	var l := _lift(code)
	for view: MeshInstance3D in (l["body"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		view.visible = false
	var parts := 0
	for key in ["body", "pump", "lens"]:
		var part := _glb(args[key])
		if part == null:
			return -1
		if key == "body":
			part.position = Vector3(0, _deck_y(), 0)
		fresh.add_child(part)
		parts += 1
	return parts
