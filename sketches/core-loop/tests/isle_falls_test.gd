extends SceneTree

# Rule: the water of the Hanging Isle falls three hundred metres through open air and is seen from right below. Each
# stream widens all the way down and is gone before it ends, so no stream comes to a point in the sky. It follows the
# arcs of the tubes in the isle's model, of which no view draws any more, hangs on the isle, and keeps its sound.

const T := preload("res://tests/support/t.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const IsleCrown := preload("res://src/presentation/isle_crown.gd")
const IsleFalls := preload("res://src/presentation/isle_falls.gd")

const MAP := "park_islands"
# A tube of the model is at most this far from the middle of its stream.
const TUBE_M := 6.5

var t := T.new("isle_falls_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % MAP))
	var parent := Node3D.new()
	root.add_child(parent)
	var isle: Node3D = ParkRecipes.place_landmark(park, parent, func(_x: float, _z: float) -> float: return 0.0)
	# The game dresses the isle when it already stands in the world.
	await process_frame
	var tubes := _tubes(isle)
	var far: MeshInstance3D = isle.get_node(IsleFalls.FAR)
	var whole := far.mesh
	IsleCrown.dress(isle, Vector3.ZERO)
	_streams(isle, tubes)
	_no_tubes(isle, far, whole)
	quit(t.verdict())


# Every corner of the falling water in the model, seen from the middle of the isle.
func _tubes(isle: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var view: MeshInstance3D = isle.get_node("landmark_sky_island")
	for s in view.mesh.get_surface_count():
		if _falling(view, s):
			for at: Vector3 in view.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(view.transform * at)
	return out


static func _falling(view: MeshInstance3D, surface: int) -> bool:
	var paint := view.get_active_material(surface) as ShaderMaterial
	return paint != null and paint.get_shader_parameter("falling") == true


func _streams(isle: Node3D, tubes: PackedVector3Array) -> void:
	var falls := isle.get_node_or_null(IsleFalls.NAME) as MeshInstance3D
	if not t.check("the water hangs on the isle itself and goes where the isle goes", falls != null and not falls.top_level
		and falls.transform == Transform3D.IDENTITY):
		return
	var arrays := falls.mesh.surface_get_arrays(0)
	var shares: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var looks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faults := []
	var ends := 0
	for i in range(2, shares.size()):
		if shares[i].y == 0.0:
			continue
		if looks[i].x <= looks[i - 2].x or looks[i].y > looks[i - 2].y or places[i].y >= places[i - 2].y:
			faults.append("point %d" % i)
		if shares[i].y == 1.0:
			ends += 1
			if looks[i].y > 0.001 or looks[i].x < 10.0:
				faults.append("end %d: %.1f m wide, %.2f left" % [i, looks[i].x * 2.0, looks[i].y])
	t.check("each stream widens and thins all the way and is gone at its end", faults.is_empty() and ends == 6, "%d ends; %s" % [ends, faults])
	var widest := 0.0
	for at in tubes:
		var near := INF
		for middle in places:
			if absf(middle.y - at.y) < 12.0:
				near = minf(near, Vector2(middle.x - at.x, middle.z - at.z).length())
		widest = maxf(widest, near)
	t.check("the streams fall where the model's water falls", tubes.size() > 100 and widest < TUBE_M, "%d corners, %.1f m off" % [tubes.size(), widest])


func _no_tubes(isle: Node3D, far: MeshInstance3D, whole: Mesh) -> void:
	var drawn := []
	for view: MeshInstance3D in isle.find_children("landmark_sky_island*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			if _falling(view, s):
				drawn.append("%s %d" % [view.name, s])
	t.check("no near view draws the tubes", drawn.is_empty(), str(drawn))
	var before := _count(whole)
	var after := _count(far.mesh)
	t.check("the far view had tubes and has none now", before.x > 0 and after.x == 0, "%d, then %d" % [before.x, after.x])
	t.eq("the far view keeps all of its rock", after.y, before.y)
	t.check("and its paint", far.mesh.surface_get_material(0) == whole.surface_get_material(0))
	var spray = isle.find_child("WorldFx_spill_falls", true, false)
	if t.check("the falls keep their sound", spray != null and spray.has_voice()):
		var seen := isle.find_children("*spill_falls*", "GeometryInstance3D", true, false).filter(func(n): return n.layers != 0)
		t.check("no drops hang in the air where the tubes ended", seen.is_empty(), str(seen))


# Triangles of water, and of all the rest.
static func _count(mesh: Mesh) -> Vector2i:
	var out := Vector2i.ZERO
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, corners.size(), 3):
			if IsleFalls.is_water(arrays[Mesh.ARRAY_COLOR][corners[i]]):
				out.x += 1
			else:
				out.y += 1
	return out
