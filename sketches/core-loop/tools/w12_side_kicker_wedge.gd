extends "res://tools/w12_side_rig.gd"

const Arena := preload("res://src/boss/arena.gd")
const BowlDress := preload("res://src/presentation/arena_bowl_dress.gd")
const Palette := preload("res://src/core/palette.gd")

const VIEWS := {
	"kicker_wedge": {"gap": 9.0, "arena": [Vector3(0, 10, -28), Vector3(0, 1, 3.5)], "hero": [Vector3(9.0, 7.0, -1.5), Vector3(0, 0.6, 3.3)]},
}
const LAYER_RANGE := {"kicker_wedge": [[45.0, 10.0], [24.0, 6.0]]}
const RANGE_DISTANCES := {"kicker_wedge": [10.0, 25.0, 65.0]}
const TOGGLE_DISTANCE := {"kicker_wedge": 35.0}
const FADE_DISTANCES := {"kicker_wedge": [41.0, 42.0, 43.0, 44.0, 45.0, 46.0, 47.0, 48.0, 49.0, 50.0, 51.0, 52.0, 53.0, 54.0, 55.0, 56.0, 57.0]}


func _default_subject() -> String:
	return "kicker_wedge"


func _slots_on_today(_subject: String) -> bool:
	return false


func _place_balls(_subject: String, scene_root: Node3D, _fresh: Node3D, gap: float) -> Array[MeshInstance3D]:
	return [
		_ball(scene_root, Vector3(0, 0, 4.0)),
		_ball(scene_root, Vector3(gap, 0, -2.5)),
		_ball(scene_root, Vector3(-gap, 0, -2.5)),
	]


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var s := Vector3.UP.cross(Vector3.FORWARD * -1.0).normalized() * Arena.KICKER_HALF_WIDTH
	var end := Vector3(0, 0, Arena.KICKER_LENGTH)
	var top := Vector3.UP * Arena.KICKER_TOP
	var p := [-s, s, end - s, end + s, end - s + top, end + s + top]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in [[0, 1, 5, 4], [4, 5, 3, 2]]:
		for k in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(p[q[k]])
	for k in [0, 4, 2, 1, 3, 5]:
		st.add_vertex(p[k])
	st.generate_normals()
	var old := MeshInstance3D.new()
	old.name = "Kicker"
	old.mesh = st.commit()
	var mat: StandardMaterial3D = BowlDress.new()._slot_material("foundry_copper")
	mat.albedo_color = Palette.COPPER
	old.material_override = mat
	today.add_child(old)
	return 1 if _add_glbs(fresh, args, ["body", "lens"]) == 2 else -1
