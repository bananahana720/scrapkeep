extends "res://tools/w12_side_rig.gd"

const Palette := preload("res://src/core/palette.gd")
const StageMap := preload("res://src/world/stage_map.gd")

const JUKEBOX_CABINET := [Vector3(1.8, 2.6, 1.2), Vector3(0, 1.3, 0)]
const JUKEBOX_GRILLE := [Vector3(1.4, 1.2, 0.1), Vector3(0, 1.7, -0.62)]
const JUKEBOX_PAD := [Vector3(2.4, 0.1, 2.4), Vector3(0, 0.05, -1.6)]
const VIEWS := {
	"moss_jukebox": {"gap": 3.5, "arena": [Vector3(0, 8, -28), Vector3(0, 1.3, 0)], "hero": [Vector3(-0.5, 1.55, -3.9), Vector3(0, 1.38, 0)]},
}
const LAYER_RANGE := {"moss_jukebox": [[30.0, 8.0], [14.0, 3.0]]}
const RANGE_DISTANCES := {"moss_jukebox": [6.0, 18.0, 45.0]}
const TOGGLE_DISTANCE := {"moss_jukebox": 20.0}
const FADE_DISTANCES := {"moss_jukebox": [19.0, 20.0, 21.0, 22.0, 23.0, 24.0, 25.0, 26.0, 27.0, 28.0, 29.0, 30.0, 31.0, 32.0, 33.0, 34.0, 35.0, 36.0, 37.0, 38.0, 39.0, 40.0, 41.0]}


func _default_subject() -> String:
	return "moss_jukebox"


func _extra_args() -> Dictionary:
	return {"trim": "", "feet": ""}


func _sun_rotation(_subject: String) -> Vector3:
	return Vector3(-45, 200, 0)


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 0.8)),
		_ball(scene_root, Vector3(gap + 2.8, 0, 0.8)),
		_ball(scene_root, Vector3(-gap - 2.8, 0, 0.8)),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var rows := [
		[JUKEBOX_CABINET, StageMap.dressed_surface(Palette.RUST, 1, JUKEBOX_CABINET[0], Palette.CHARCOAL)],
		[JUKEBOX_GRILLE, Palette.solid(Palette.AMBER, 1.2)],
		[JUKEBOX_PAD, StageMap.dressed_surface(Palette.AMBER, 3, JUKEBOX_PAD[0], Palette.CHARCOAL)],
	]
	for row: Array in rows:
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = row[0][0]
		box.mesh = mesh
		box.position = row[0][1]
		box.material_override = row[1]
		today.add_child(box)
	return _add_glbs(fresh, args, ["body", "trim", "feet"])
