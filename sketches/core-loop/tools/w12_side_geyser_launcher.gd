extends "res://tools/w12_side_rig.gd"

const GEYSER_SPEC := {"kind": "launcher", "id": "geyser", "style": "geyser", "radius": 3.5, "floor": 16.0, "min_flight": 2.2, "charge": 3.0}
const MOUTH_LIFT := 1.0
const TODAY_COLUMN_SCALE := 0.2
const VIEWS := {
	"geyser_launcher": {"gap": 10.0, "arena": [Vector3(0, 12, 36), Vector3(0, 1, 0)], "hero": [Vector3(4.5, 5.6, 6.4), Vector3(0, 0.2, 0)]},
}
const LAYER_RANGE := {"geyser_launcher": [[40.0, 10.0], [24.0, 4.0]]}
const RANGE_DISTANCES := {"geyser_launcher": [8.0, 20.0, 55.0]}
const TOGGLE_DISTANCE := {"geyser_launcher": 32.0}
const FADE_DISTANCES := {"geyser_launcher": [29.0, 30.0, 31.0, 32.0, 33.0, 34.0, 35.0, 36.0, 37.0, 38.0, 39.0, 40.0, 41.0, 42.0, 43.0, 44.0, 45.0, 46.0, 47.0, 48.0, 49.0, 50.0, 51.0, 52.0]}


func _default_subject() -> String:
	return "geyser_launcher"


func _extra_args() -> Dictionary:
	return {"grate": "", "fittings": ""}


func _after_slots(_subject: String, fresh: Node3D) -> void:
	_role(fresh, "amber")


func _extra_side_shots(_subject: String, cam: Camera3D, _today: Node3D, fresh: Node3D, ref: Image, _heroes: Array, balls: Array[MeshInstance3D], view: Dictionary, out: String, tag: String) -> void:
	var hero: Array = view["hero"]
	for stray in balls:
		stray.visible = false
	var probe := _ball(fresh.get_parent(), fresh.position - Vector3(0, MOUTH_LIFT, 0))
	var seated: Image = await _shot(cam, fresh.position + hero[0], fresh.position + hero[1], out.path_join("%s_hero_seated.png" % tag))
	print("W12_FIX_BALL seated centre=", probe.position, " mouth=", fresh.position)
	probe.position = fresh.position + Vector3(-7.5, 0, 0)
	var approach: Image = await _shot(cam, fresh.position + hero[0], fresh.position + hero[1], out.path_join("%s_hero_approach.png" % tag))
	print("W12_FIX_BALL approach centre=", probe.position, " mouth=", fresh.position)
	_sheet([ref, seated, approach], out.path_join("%s_sheet_balls.png" % tag), 540)
	probe.visible = false
	for stray in balls:
		stray.visible = true


func _build_subject(_subject: String, today: Node3D, fresh: Node3D, args: Dictionary, _scene_root: Node3D, _gap: float) -> int:
	var c = _launcher_rig(today, GEYSER_SPEC, "geyser")
	(c.launchers[0]["arm"] as Node3D).scale = Vector3(1.0, TODAY_COLUMN_SCALE, 1.0)
	fresh.position.y = MOUTH_LIFT
	return _add_glbs(fresh, args, ["body", "grate", "fittings"])
