extends "res://tools/w12_side_rig.gd"

const Scenery := preload("res://src/presentation/spillway_scenery.gd")

const VIEWS := {
	"cottonwood": {"gap": 10.0, "arena": [Vector3(0, 14, 80), Vector3(0, 7, 0)], "hero": [Vector3(2.5, 6.0, 16), Vector3(0, 6.6, 0)]},
}
const LAYER_RANGE := {"cottonwood": [[50.0, 10.0], [30.0, 4.0]]}
const RANGE_DISTANCES := {"cottonwood": [12.0, 30.0, 80.0]}
const TOGGLE_DISTANCE := {"cottonwood": 40.0}
const FADE_DISTANCES := {"cottonwood": [50.0, 54.0, 57.0, 58.0, 59.0, 60.0, 61.0]}


func _default_subject() -> String:
	return "cottonwood"


func _extra_args() -> Dictionary:
	return {"crown": ""}


func _layer_cast_shadow(_subject: String) -> bool:
	return false


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var trunks: Array[Transform3D] = [Transform3D(Basis.IDENTITY.scaled(Vector3(0.55, 3, 0.55)), Vector3(0, 3, 0))]
	var leaves: Array[Transform3D] = [Transform3D(Basis.IDENTITY.scaled(Vector3(5, 4, 4)), Vector3(-2, 6, 0)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(4, 5, 4)), Vector3(2, 8, 1))]
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.7
	trunk.bottom_radius = 1.0
	trunk.height = 2.0
	trunk.radial_segments = 6
	trunk.rings = 1
	var canopy := SphereMesh.new()
	canopy.radius = 1.0
	canopy.height = 2.0
	canopy.radial_segments = 6
	canopy.rings = 2
	Scenery._batch(today, "CottonwoodTrunks", trunk, trunks, Color("766744"))
	Scenery._batch(today, "CottonwoodCrowns", canopy, leaves, Color("728249"))
	return _add_glbs(fresh, args, ["body", "crown"])
