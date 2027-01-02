extends SceneTree

# A loose stone with a coarser shape carries both in one mesh, and the engine changes over once the coarser one strays by
# less than a pixel. So no corner of either shape may be farther than STRAYS_M (far_stones.gd) from the other shape's surface, in
# the mesh of one metre, and a lot of large stones must say how large its largest is.
# guards: src/world/park/far_stones.gd _shapes _largest
# PLANT --plant-tight -> [w1_block_a_lod1: the two shapes are nowhere farther apart than they say]
# PLANT --plant-unbiased -> [park_kilns: every lot of large stones says how large its largest is]

const T := preload("res://tests/support/t.gd")
const Rubble := preload("res://src/world/park/far_stones.gd")
# One park of each kind of stone first, the others only while a model has not turned up.
const PARKS := ["park_kilns", "park_pit", "park_crown", "park_dam", "park_flume", "park_islands", "park_sinkhole", "park_track"]
const TIGHT_M := 0.02
const Plain := preload("res://src/world/park/rubble.gd")

var t := T.new("rubble_shapes_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wanted := _coarse_models()
	var _ok := t.check("there are models with a coarser shape", wanted.size() > 20, str(wanted.size()))
	for map_id: String in PARKS:
		if wanted.is_empty():
			break
		var stones := Rubble.new()
		root.add_child(stones)
		stones.start(map_id, false)
		var views: Array[Node] = stones.find_children("*", "MultiMeshInstance3D", false, false)
		for view: MultiMeshInstance3D in views:
			var mesh: ArrayMesh = view.multimesh.mesh as ArrayMesh
			var model := _model_of(mesh, wanted)
			if model != "":
				var _gone := wanted.erase(model)
				_check_shapes(model, mesh)
		if map_id == PARKS[0]:
			_check_lots(map_id, views)
			_check_same_stones(map_id, views)
		stones.free()
	_ok = t.check("every model with a coarser shape was found in a park", wanted.is_empty(), str(wanted.keys()))
	await _check_left_midway(PARKS[0])
	Rubble.reset_for_tests()
	quit(t.verdict())


# {model: the corners of its own file, shrunk or grown to one metre}
func _coarse_models() -> Dictionary:
	var out := {}
	var names: Array = Rubble.SHELF_MODELS.values()
	for world: String in Rubble.MODELS:
		names.append_array(Rubble.MODELS[world])
	for model: String in names:
		var file: String = Rubble.KIT % model
		if not Rubble.COARSER.has(model) or out.has(model):
			continue
		var scene: Node = (load(file) as PackedScene).instantiate()
		var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var arrays := view.mesh.surface_get_arrays(0)
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var used: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var metre := 1.0 / view.mesh.get_aabb().get_longest_axis_size()
		out[model] = {"count": used.size(), "box": _box(corners, used).size * metre}
		scene.free()
	return out


func _model_of(mesh: ArrayMesh, wanted: Dictionary) -> String:
	if mesh == null:
		return ""
	var arrays := mesh.surface_get_arrays(0)
	var used: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for model: String in wanted:
		if wanted[model].count == used.size() and _box(arrays[Mesh.ARRAY_VERTEX], used).size.distance_to(wanted[model].box) < 0.001:
			return model
	return ""


func _box(corners: PackedVector3Array, used: PackedInt32Array) -> AABB:
	var box := AABB(corners[used[0]], Vector3.ZERO)
	for k in used:
		box = box.expand(corners[k])
	return box


func _check_shapes(model: String, mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var fine: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lods: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", [])
	if not t.check("%s: the mesh carries one coarser shape" % model, lods.size() == 1, str(lods.size())):
		return
	var data: PackedByteArray = lods[0]["index_data"]
	var coarse := PackedInt32Array()
	var wide := 2 if corners.size() <= 65536 else 4
	for at in range(0, data.size(), wide):
		var _added := coarse.append(data.decode_u16(at) if wide == 2 else data.decode_u32(at))
	var edge: float = lods[0]["edge_length"]
	var _r1 := t.check("%s: with fewer triangles, at the distance it says" % model,
		not coarse.is_empty() and coarse.size() < fine.size() and is_equal_approx(edge, Rubble.STRAYS_M),
		"%d of %d triangles, edge %.3f" % [floori(coarse.size() / 3.0), floori(fine.size() / 3.0), edge])
	var limit := TIGHT_M if T.plant_active("--plant-tight") else Rubble.STRAYS_M
	var worst := maxf(_farthest(corners, fine, coarse), _farthest(corners, coarse, fine))
	var _r2 := t.check("%s: the two shapes are nowhere farther apart than they say" % model, worst <= limit,
		"%.4f m, limit %.4f" % [worst, limit])


# How far the corner of one shape that is worst off lies from the surface of the other.
func _farthest(corners: PackedVector3Array, from: PackedInt32Array, to: PackedInt32Array) -> float:
	var worst := 0.0
	var done := {}
	for k in from:
		var p := corners[k]
		if done.has(p):
			continue
		done[p] = true
		var near := INF
		for i in range(0, to.size(), 3):
			near = minf(near, _to_triangle(p, corners[to[i]], corners[to[i + 1]], corners[to[i + 2]]))
			# This corner can no longer be the worst.
			if near <= worst:
				break
		worst = maxf(worst, near)
	return worst


func _to_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length_squared() > 1e-14:
		n = n.normalized()
		var foot := p - n * n.dot(p - a)
		var s := (b - a).cross(foot - a).dot(n)
		var u := (c - b).cross(foot - b).dot(n)
		var v := (a - c).cross(foot - c).dot(n)
		if (s >= 0.0 and u >= 0.0 and v >= 0.0) or (s <= 0.0 and u <= 0.0 and v <= 0.0):
			return p.distance_to(foot)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)),
		minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))


func _check_lots(map_id: String, views: Array[Node]) -> void:
	var lots := 0
	var short: Array[String] = []
	for view: MultiMeshInstance3D in views:
		if not is_equal_approx(view.visibility_range_end, Rubble.SEEN_M):
			continue
		lots += 1
		var largest := 0.0
		# Read from the buffer: headless, get_instance_transform() says every stone is one metre.
		var places := view.multimesh.buffer
		for k in range(0, places.size(), 12):
			for axis in 3:
				largest = maxf(largest, Vector3(places[k + axis], places[k + 4 + axis], places[k + 8 + axis]).length())
		var bias := 1.0 if T.plant_active("--plant-unbiased") else view.lod_bias
		if largest <= 0.0 or absf(bias - largest) > 0.001:
			short.append("%.2f for a stone of %.2f" % [bias, largest])
	var _ok := t.check("%s: every lot of large stones says how large its largest is" % map_id, lots > 10 and short.is_empty(),
		"%d lots, %d short %s" % [lots, short.size(), short.slice(0, 2)])


# Lot by lot the near shape is the one rubble.gd hangs there.
func _check_same_stones(map_id: String, views: Array[Node]) -> void:
	var plain := Plain.new()
	root.add_child(plain)
	plain.start(map_id, false)
	var others: Array[Node] = plain.find_children("*", "MultiMeshInstance3D", false, false)
	var wrong := 0
	for i in mini(views.size(), others.size()):
		var mine: Mesh = (views[i] as MultiMeshInstance3D).multimesh.mesh
		var its: Mesh = (others[i] as MultiMeshInstance3D).multimesh.mesh
		if mine.get_faces() != its.get_faces():
			wrong += 1
	var _same := t.check("%s: near the eye every lot has the stones it had" % map_id, views.size() == others.size() and wrong == 0,
		"%d of %d lots differ" % [wrong, views.size()])
	plain.free()


# A park that is left is freed lot by lot while its stones still come. Those that stay get their shapes all the same.
func _check_left_midway(map_id: String) -> void:
	Rubble.reset_for_tests()
	var stones := Rubble.new()
	root.add_child(stones)
	stones.start(map_id, true)
	var freed := 0
	for i in 250:
		await process_frame
		if stones.is_shaped():
			break
		if stones.get_child_count() == 0:
			# Another thread reads the stones meanwhile, and frames alone outrun it. Reading them here too takes as long.
			var _meanwhile := Rubble.read_stones("res://assets/park/%s/rubble.bin" % map_id)
		if stones.get_child_count() > 0 and freed < 200:
			stones.get_child(-1).free()
			freed += 1
	var _left := t.check("%s: lots freed while they wait hold up no other" % map_id, freed > 3 and stones.is_shaped(), "%d freed" % freed)
	stones.free()
