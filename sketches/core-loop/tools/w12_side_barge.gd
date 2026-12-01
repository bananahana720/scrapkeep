extends "res://tools/w12_side_rig.gd"

const HighdraftScenery := preload("res://src/presentation/highdraft_scenery.gd")
const HighdraftMap := preload("res://src/world/map_highdraft.gd")

const BARGE_LIFT := 4.0
const VIEWS := {
	"barge": {"gap": 11.0, "arena": [Vector3(0, 20, 58), Vector3(0, 4, 0)], "hero": [Vector3(-13, 13, 19), Vector3(0, 4.5, 0)]},
}
const LAYER_RANGE := {"barge": [[60.0, 8.0], [35.0, 5.0]]}
const RANGE_DISTANCES := {"barge": [12.0, 30.0, 75.0]}
const TOGGLE_DISTANCE := {"barge": 45.0}
const FADE_DISTANCES := {"barge": [58.0, 59.0, 60.0, 61.0, 62.0, 63.0, 64.0, 65.0, 66.0, 67.0, 68.0, 69.0]}


func _default_subject() -> String:
	return "barge"


func _slots_on_today(_subject: String) -> bool:
	return false


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap + 3.0, BARGE_LIFT + 1.0, 2.0)),
		_ball(scene_root, Vector3(-gap + 3.0, BARGE_LIFT + 1.0, 2.0)),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	today.position.y = BARGE_LIFT
	fresh.position.y = BARGE_LIFT
	var parts := _contraptions(today, [{"kind": "barge", "id": "barge_today", "a": Vector3.ZERO, "b": Vector3.ZERO,
		"size": HighdraftMap.BARGE_SIZE, "travel": 8.0, "dwell": 3.0, "offset": 0.0}], false)
	HighdraftScenery._barges(parts)
	return 1 if _add_glbs(fresh, args, ["body", "lens"]) == 2 else -1
