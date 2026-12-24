extends SceneTree
# A draped piece follows the ground corner by corner. Over a step in the rock its faces were pulled into hanging shards.
# (a) On even ground and on a steep but rideable slope every face stays.
# (b) Over a 3 m step no drawn face climbs the step, and the faces on both sides of it stay.
# (c) Of loose stones the one across the step goes whole, the one beside it stays whole.
# Planted: with the step taken out of the ground, (b) and (c) keep every face, so the check sees the step and nothing else.
# Evidence limit: the piece's faces; how the road looks there is stills.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

const ROW := {"id": "wash", "recipe": "lava_wash", "size": [24.0, 1.0, 12.0], "at": [0.0, 0.0], "y": 0.0, "yaw_deg": 0.0}

var _t := T.new("park_drape_step_test")


func _initialize() -> void:
	call_deferred("_run")


func _even(_x: float, _z: float) -> float:
	return 0.0


func _slope(x: float, _z: float) -> float:
	return x * 0.7


func _step(x: float, _z: float) -> float:
	return 3.0 if x > 0.3 else 0.0


func _run() -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(24.0, 12.0)
	sheet.subdivide_width = 23
	sheet.subdivide_depth = 11
	var whole := _faces(sheet)
	_t.eq("(a) even ground keeps every face", _draped(sheet, "lava_wash", _even).size(), whole)
	_t.eq("(a) a 35 degree slope keeps every face", _draped(sheet, "lava_wash", _slope).size(), whole)
	var over := _draped(sheet, "lava_wash", _step)
	_t.check("(b) no face climbs the step", over.all(func(rise: float) -> bool: return rise < 1.5), str(over.max()))
	_t.eq("(b) only the one column of faces on the step goes", whole - over.size(), 24)

	var stones := _stones([Vector3(0.0, 0.0, 0.0), Vector3(5.0, 0.0, 0.0)])
	_t.eq("(c) even ground keeps both stones", _draped(stones, "lava_wash_levee", _even).size(), 24)
	_t.eq("(c) the stone across the step goes whole, the other stays", _draped(stones, "lava_wash_levee", _step).size(), 12)
	quit(_t.verdict())


func _faces(mesh: Mesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _stones(places: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	var box := BoxMesh.new()
	for place: Vector3 in places:
		tool.append_from(box, 0, Transform3D(Basis.IDENTITY, place))
	return tool.commit()


## How much each drawn face rises.
func _draped(mesh: Mesh, label: String, ground: Callable) -> Array:
	var node := Node3D.new()
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	node.add_child(view)
	ParkRecipes.drape(node, ROW, Transform3D.IDENTITY, ground)
	var out := []
	if view.mesh.get_surface_count() > 0:
		var arrays := view.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, faces.size(), 3):
			var ys := [corners[faces[t]].y, corners[faces[t + 1]].y, corners[faces[t + 2]].y]
			out.append(ys.max() - ys.min())
	node.free()
	return out
