extends SceneTree

const CEILING_V := 180
const CEILING_T := 120
const CEILING_D := 2
const FALL_X := [-103.0, -47.0, 37.0, 93.0]
const T := preload("res://tests/support/t.gd")
var _t := T.new("water_edges_test")


func _initialize() -> void:
	call_deferred("_run")


func _in_box(p: Vector3, center: Vector3, size: Vector3) -> bool:
	var half := size * 0.5 + Vector3.ONE * 0.001
	return absf(p.x - center.x) <= half.x and absf(p.y - center.y) <= half.y and absf(p.z - center.z) <= half.z


func _run() -> void:
	var packed := load("res://assets/models/world_one/water_edges.glb") as PackedScene
	_t.check("water_edges.glb loads", packed != null)
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	var verts := 0
	var tris := 0
	var surfaces_ok := true
	var bounds_ok := true
	var opaque_ok := true
	var names: Array[String] = []
	for m in meshes:
		var mi := m as MeshInstance3D
		names.append(String(mi.name))
		surfaces_ok = surfaces_ok and mi.mesh.get_surface_count() == 1
		var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
		opaque_ok = opaque_ok and (mat == null or mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
		var arrays := mi.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		verts += vs.size()
		tris += idx.size() / 3
		var world := mi.global_transform
		for v in vs:
			var p := world * v
			if mi.name == "Tailrace":
				bounds_ok = bounds_ok and _in_box(p, Vector3(0, 28, 217), Vector3(276, 0.4, 28))
			else:
				var inside := false
				for fx in FALL_X:
					inside = inside or _in_box(p, Vector3(fx, 75, 227), Vector3(14, 90, 0.5))
				bounds_ok = bounds_ok and inside
	names.sort()
	_t.check("two batches named SpillSheets and Tailrace: %s" % str(names), names == ["SpillSheets", "Tailrace"])
	_t.check("vertices %d <= %d" % [verts, CEILING_V], verts <= CEILING_V)
	_t.check("triangles %d <= %d (and above the 60 T of the boxes)" % [tris, CEILING_T], tris <= CEILING_T and tris > 60)
	_t.check("%d draws <= %d, one surface each" % [meshes.size(), CEILING_D], meshes.size() <= CEILING_D and surfaces_ok)
	_t.check("no alpha surface", opaque_ok)
	_t.check("every vertex inside the box it replaces (no silhouette growth)", bounds_ok)
	scene.free()
	quit(_t.verdict())
