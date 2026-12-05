extends SceneTree

const T := preload("res://tests/support/t.gd")
const PATH := "res://assets/models/world_one/dam.glb"
const FACE_Z := 236.0
const OLD_STAND_OFF := 1.225
const MAX_TRIS := 3000
const MAX_VERTS := 9000
const MAX_SURFACES := 3
const SLOTS := ["paint", "bare_metal", "rubber"]
var _t := T.new("dam_asset_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(PATH), state)
	_t.check("dam.glb loads", err == OK)
	var scene := doc.generate_scene(state) as Node3D
	root.add_child(scene)
	var views := scene.find_children("*", "MeshInstance3D", true, false)
	_t.check("one mesh object", views.size() == 1)
	var tris := 0
	var verts := 0
	var surfaces := 0
	var box := AABB()
	var first := true
	var slots_ok := true
	var opaque := true
	for view: MeshInstance3D in views:
		surfaces += view.mesh.get_surface_count()
		for s in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			tris += idx.size() / 3
			verts += pos.size()
			for v in pos:
				var w := view.global_transform * v
				box = AABB(w, Vector3.ZERO) if first else box.expand(w)
				first = false
			var mat := view.mesh.surface_get_material(s)
			slots_ok = slots_ok and mat != null and mat.resource_name in SLOTS
			if mat is BaseMaterial3D:
				opaque = opaque and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	_t.check("%d triangles within 1500..%d (old blocks 3024)" % [tris, MAX_TRIS], tris >= 1500 and tris <= MAX_TRIS)
	_t.check("%d vertices within %d" % [verts, MAX_VERTS], verts <= MAX_VERTS)
	_t.check("%d colour-pass surfaces within %d" % [surfaces, MAX_SURFACES], surfaces <= MAX_SURFACES)
	_t.check("material slots are paint, bare_metal, rubber only", slots_ok)
	_t.check("no alpha surface", opaque)
	print("bounds x %.2f..%.2f y %.2f..%.2f z %.3f..%.3f" % [box.position.x, box.end.x, box.position.y, box.end.y, FACE_Z + box.position.z, FACE_Z + box.end.z])
	_t.check("no vertex stands off the face more than the old blocks' %.3f m (plane z %.3f)" % [OLD_STAND_OFF, FACE_Z - OLD_STAND_OFF],
		box.position.z >= -OLD_STAND_OFF - 0.001 and box.end.z <= 0.15)
	_t.check("inside the wall's extent: x within 133 m of centre, height 26..116 m",
		box.position.x >= -133.0 and box.end.x <= 133.0 and box.position.y >= 26.0 and box.end.y <= 116.0)
	scene.free()
	var source := FileAccess.get_file_as_string("res://src/presentation/spillway_scenery.gd")
	_t.check("the 252 BlockFaces boxes are gone from spillway_scenery.gd and the dam asset is placed",
		not source.contains("BlockFaces") and source.contains("_dam_detail(scenery)"))
	var stage := Node3D.new()
	var built = load("res://src/presentation/spillway_scenery.gd").build(stage)
	var dam: MeshInstance3D = built.find_child("DamDetail", true, false)
	var want := {"paint": 0.8, "bare_metal": 0.45, "rubber": 0.95}
	var got := {}
	if dam != null:
		for surface in dam.mesh.get_surface_count():
			var material: StandardMaterial3D = dam.mesh.surface_get_material(surface)
			got[material.resource_name] = material.roughness
	var rough_ok := got.size() == want.size()
	for slot in want:
		rough_ok = rough_ok and got.has(slot) and absf(got[slot] - want[slot]) < 0.005
	print("dam surfaces %s" % got)
	_t.check("the dam is its own node of at most 3 draws, roughness per slot as the sheet sets it",
		dam != null and dam.material_override == null and dam.mesh.get_surface_count() <= 3 and rough_ok)
	stage.free()
	quit(_t.verdict())
