extends SceneTree

# The powerhouse building models take World 1's own materials when they stand as park rows. Every surface of every
# building piece is named after one of five materials; each name must be dressed, and by the right set.
# Planted: a surface with a name nobody knows keeps the material it came with, so the sweep would see a gap.

const Scenery := preload("res://src/presentation/spillway_scenery.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "res://assets/models/world_one/"
const BUILDING := ["concrete_bay", "concrete_bay_detail1", "concrete_bay_detail2", "roof_slab", "brick_infill_whole", "brick_infill_loose",
	"brick_chunks", "wall_panel_tide", "wall_panel_clean", "steel_window", "steel_window_broken", "steel_window_panes",
	"roof_glass", "roof_glass_broken", "roof_glass_shards", "steel_shutter", "steel_shutter_folded"]
const WANT := {"brick": "w1_brick", "concrete": "w1_concrete", "teal_paint": "w1_teal_paint", "window_glass": "w1_window_glass", "steel": "w1_sluice_iron"}

var _t := T.new("powerhouse_slots_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seen := {}
	for id: String in BUILDING:
		var wrong := []
		for face: Array in _dressed((load(DIR + "ph_%s.glb" % id) as PackedScene).instantiate(), id):
			seen[face[0]] = true
			if not WANT.has(face[0]) or face[1] != WANT[face[0]]:
				wrong.append(face)
		_t.check("every surface of ph_%s wears its World 1 material" % id, wrong.is_empty(), str(wrong))
	_t.eq("the pieces use all five materials", seen.size(), WANT.size())
	var odd := Node3D.new()
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.resource_name = "none_such"
	view.mesh.material = mat
	odd.add_child(view)
	_t.eq("planted: an unknown name is left as it came", _dressed(odd, "odd"), [["none_such", ""]])
	quit(_t.verdict())


# [name the model gave, name of the material it wears] for each surface, after the piece arrived as a park row.
func _dressed(piece: Node3D, id: String) -> Array:
	var stage := Node3D.new()
	var rows := Node3D.new()
	rows.name = "ParkRows"
	stage.add_child(rows)
	root.add_child(stage)
	Scenery.dress_park_architecture(stage)
	piece.name = "hall_" + id
	rows.add_child(piece)
	var out := []
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var worn := view.get_surface_override_material(i)
			out.append([view.mesh.surface_get_material(i).resource_name, worn.resource_name if worn != null else ""])
	stage.free()
	return out
