extends "res://tools/w12_side_rig.gd"

const CANNON_SPEC := {"kind": "launcher", "id": "cannon", "style": "cannon", "radius": 4.0, "floor": 34.0, "min_flight": 2.6, "charge": 2.5}
const MOUTH_LIFT := 1.0
const VIEWS := {
	"cannon_launcher": {"gap": 13.0, "arena": [Vector3(30, 14, 34), Vector3(0, 2, -4)], "hero": [Vector3(15, 4.6, 4.5), Vector3(0.5, 1.8, -5.4)]},
}
const LAYER_RANGE := {"cannon_launcher": [[50.0, 12.0], [26.0, 6.0]]}
const RANGE_DISTANCES := {"cannon_launcher": [10.0, 30.0, 75.0]}
const TOGGLE_DISTANCE := {"cannon_launcher": 35.0}
const FADE_DISTANCES := {"cannon_launcher": [35.0, 36.0, 37.0, 38.0, 39.0, 40.0, 41.0, 42.0, 43.0, 44.0, 45.0, 46.0, 47.0, 48.0, 49.0, 50.0, 51.0, 52.0, 53.0, 54.0, 55.0, 56.0, 57.0, 58.0, 59.0, 60.0, 61.0, 62.0, 63.0, 64.0, 65.0]}
const FADE2_DISTANCES := {"cannon_launcher": [17.0, 18.0, 19.0, 20.0, 21.0, 22.0, 23.0, 24.0, 25.0, 26.0, 27.0, 28.0, 29.0, 30.0, 31.0, 32.0, 33.0, 34.0]}


func _default_subject() -> String:
	return "cannon_launcher"


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(-gap + 4.0, 0, 6.0)),
		_ball(scene_root, Vector3(gap, 0, 0)),
		_ball(scene_root, Vector3(-gap, 0, 0)),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, scene_root: Node3D, gap: float) -> int:
	_launcher_rig(today, CANNON_SPEC, "cannon")
	var code := Node3D.new()
	code.name = "fresh_code"
	code.position = Vector3(gap, 0, 0)
	scene_root.add_child(code)
	_launcher_rig(code, CANNON_SPEC, "ring_and_dial_only")
	fresh.position.y = MOUTH_LIFT
	return _add_glbs(fresh, args, ["body", "lens"])
