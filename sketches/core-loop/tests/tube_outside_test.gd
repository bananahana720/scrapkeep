# smoke: fixed-fps=90 timeout=120s
# PLANT --plant-no-outside -> [ring_tube_1: a player beside it sees a wall]
extends SceneTree

const T := preload("res://tests/support/t.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Outside := preload("res://src/world/tube_outside.gdshader")

# A return tube stands free in the park, so a player beside it looks at its outside:
# - The wall nearest to them is drawn, all along the closed tube. Only its mouth shows the lit inside.
# - From inside it looks as before: the outside is not drawn there and throws no shadow.

const PARK := "res://src/world/park/park_sinkhole.json"
const BESIDE_M := 40.0
const EVERY_M := 5.0
const SIDES := 12

var _t := T.new("tube_outside_test")


func _initialize() -> void:
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	@warning_ignore("unsafe_method_access")
	var tubes: Array = park["contraption_rows"].filter(func(row: Variant) -> Variant: return row["kind"] == WaterTube.KIND)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq("the park has tubes that stand free", tubes.any(func(row: Variant) -> Variant: return row.has("return_m")), true)
	for row: Dictionary in tubes:
		var tube := WaterTube.new()
		root.add_child(tube)
		tube.plan(row, func(x: float, z: float, _lift: float) -> Vector3: return Vector3(x, -99.85, z))
		tube.build()
		var bore: MeshInstance3D = tube.find_child("Bore", true, false)
		var outside: MeshInstance3D = tube.find_child("Outside", true, false)
		if T.plant_active("--plant-no-outside") and outside != null:
			outside.free()
			outside = null
		if row.has("return_m"):
			_stands_free(row["id"], tube, bore, outside)
		else:
			@warning_ignore("return_value_discarded")
			_t.eq("%s: rock lies over it, so it needs no outside" % row["id"], outside == null, true)
		tube.free()
	quit(_t.verdict())


func _stands_free(id: String, tube: Variant, bore: MeshInstance3D, outside: MeshInstance3D) -> void:
	var way: Variant = tube.course
	var wall := bore.mesh.generate_triangle_mesh()
	var looks := 0
	var holes := 0
	var wrong_inside := 0
	@warning_ignore("unsafe_method_access")
	var s: float = way.throat() + EVERY_M
	while s < way.total:
		@warning_ignore("unsafe_method_access")
		var middle: Vector3 = way.frame(s).origin
		for i in SIDES:
			@warning_ignore("unsafe_method_access")
			var out: Vector3 = way.frame(s).basis * Vector3(cos(TAU * i / SIDES), sin(TAU * i / SIDES), 0.0)
			var from_out := _first(wall, middle + out * BESIDE_M, middle)
			var from_in := _first(wall, middle, middle + out * BESIDE_M)
			looks += 1
			# The iron's own face looks inward. A wall met on its back is drawn by the outside alone.
			holes += int(from_out == -1 and outside == null)
			wrong_inside += int(from_in != 1)
		s += EVERY_M
	@warning_ignore("return_value_discarded")
	_t.eq("%s: (premise) looks at the tube" % id, looks > 100, true)
	@warning_ignore("return_value_discarded")
	_t.eq("%s: a player beside it sees a wall" % id, holes, 0)
	@warning_ignore("return_value_discarded")
	_t.eq("%s: from inside every wall is the lit iron" % id, wrong_inside, 0)
	if outside == null:
		return
	var skin: ShaderMaterial = outside.material_override
	@warning_ignore("return_value_discarded")
	_t.eq("%s: the outside is the same wall" % id, outside.mesh == bore.mesh, true)
	@warning_ignore("return_value_discarded")
	_t.eq("%s: only its outer side is drawn" % id, skin.shader == Outside and "cull_front" in Outside.code, true)
	@warning_ignore("return_value_discarded")
	_t.eq("%s: it throws no shadow" % id, outside.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


# How the first wall on the way is met: 1 on its face, -1 on its back, 0 for none.
func _first(wall: TriangleMesh, from: Vector3, to: Vector3) -> int:
	var met := wall.intersect_segment(from, to)
	if met.is_empty():
		return 0
	var faces := wall.get_faces()
	var k: int = met["face_index"] * 3
	return 1 if (faces[k + 1] - faces[k]).cross(faces[k + 2] - faces[k]).dot(to - from) > 0.0 else -1
