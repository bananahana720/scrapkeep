extends "res://tools/w12_side_rig.gd"

const Fabricators := preload("res://src/build/fabricators.gd")

const VIEWS := {
	"fabricator_hoop": {"gap": 13.0, "arena": [Vector3(0, 10, 44), Vector3(0, 4, 0)], "hero": [Vector3(2.5, 4.6, 11.5), Vector3(0, 4.4, 0)]},
}
const LAYER_RANGE := {"fabricator_hoop": [[45.0, 6.0], [25.0, 4.0]]}
const RANGE_DISTANCES := {"fabricator_hoop": [10.0, 22.0, 55.0]}
const TOGGLE_DISTANCE := {"fabricator_hoop": 35.0}
const FADE_DISTANCES := {"fabricator_hoop": [42.0, 45.0, 47.0, 49.0, 50.0, 51.0, 52.0]}


func _default_subject() -> String:
	return "fabricator_hoop"


func _after_slots(_subject: String, fresh: Node3D) -> void:
	_role(fresh, "live")


func _extra_side_shots(_subject: String, cam: Camera3D, _today: Node3D, fresh: Node3D, _ref: Image, heroes: Array, _balls: Array[MeshInstance3D], view: Dictionary, out: String, tag: String) -> void:
	var hero: Array = view["hero"]
	_role(fresh, "slate")
	var short: Image = await _shot(cam, fresh.position + hero[0], fresh.position + hero[1], out.path_join("%s_hero_short.png" % tag))
	heroes.insert(2, short)
	_role(fresh, "live")


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var fabs := Fabricators.new()
	today.add_child(fabs)
	fabs.add_at(today.global_position, Vector3(0, 0, -1), "hot_rivets")
	fabs.step(Vector3(0, 0, 500), 0.0, 9999, [])
	var hoop := _glb(args["body"])
	if hoop == null:
		return -1
	fresh.add_child(hoop)
	return hoop.find_children("socket_*", "Node3D", true, false).size()
