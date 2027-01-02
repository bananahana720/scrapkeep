@warning_ignore_start("return_value_discarded", "integer_division", "unsafe_cast")
extends SceneTree

# Rule: a model with many triangles is drawn with fewer from afar, by src/core/detail_chain.gd.
# Every loose stone has a baked mesh that is still its source model at full detail, with steps no
# larger than their shares and no earlier than their distances. Every view of stones is told the
# largest scale it draws, and no batch is larger than one may be. A model with more than BIG
# triangles in one mesh has lower steps, or stands in fixtures/detail_chain_known.json, which only shrinks.
# A bake of an old source, a mesh without steps, a view with bias 1 and made-up rows must be caught.

const T := preload("res://tests/support/t.gd")
const DetailChain := preload("res://src/core/detail_chain.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const KNOWN := "res://tests/fixtures/detail_chain_known.json"
const MAP := "park_dam"
const BIG := 4500
# Corners nearer than this are the same place, for a stone one metre long.
const SAME_M := 0.0001
# A sister of a model is a file in its folder whose name differs by one of these ends only.
const STEP_END := "_(lod\\d+|mid|far|detail\\d+m?)$"
const LOD_NAME := "(?i)(?:^|[_. -])lod[_ ]?(\\d+)"

var t := T.new("detail_chain_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rocks()
	_views()
	_models()
	quit(t.verdict())


func _rocks() -> void:
	var names := Rubble.every_model()
	t.check("there are rocks to look at", names.size() > 20, str(names.size()))
	for name: String in names:
		var path: String = Rubble.CHAINED % name
		if not t.check("%s: the baked file exists" % name, ResourceLoader.exists(path), path):
			continue
		var baked: Mesh = load(path)
		var source := Rubble.one_metre(Rubble.KIT % name)
		t.check("%s: full detail is the source model's" % name, _same(source, baked),
			"%d triangles, source %d" % [baked.get_faces().size() / 3, source.get_faces().size() / 3])
		var wrong := _step_faults(DetailChain.steps_of(baked))
		t.check("%s: steps" % name, wrong.is_empty(), "%s %s" % [DetailChain.steps_of(baked), wrong])
	var first := Rubble.one_metre(Rubble.KIT % names[0])
	t.check("planted: a mesh without steps is caught", not _step_faults(DetailChain.steps_of(first)).is_empty())
	var full := first.get_faces().size() / 3
	var good: Array[Vector2] = [Vector2(full, 0.0)]
	for step in DetailChain.SHARES.size():
		good.append(Vector2(floorf(full * DetailChain.SHARES[step]), DetailChain.edge(step, 1.0)))
	t.check("made-up steps on their shares and distances pass", _step_faults(good).is_empty(), str(_step_faults(good)))
	var fat := good.duplicate()
	fat[1].x = full * DetailChain.SHARES[0] + 2.0
	t.check("planted: a step over its share is caught", not _step_faults(fat).is_empty())
	var early := good.duplicate()
	early[1].y = DetailChain.edge(0, 1.0) * 0.5
	t.check("planted: a step that comes too early is caught", not _step_faults(early).is_empty())
	var back := good.duplicate()
	back[2].y = back[1].y
	t.check("planted: edges that do not rise are caught", not _step_faults(back).is_empty())
	var arrays := first.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	points[0] += Vector3(0.01, 0.0, 0.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	var changed := ArrayMesh.new()
	changed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	t.check("planted: a source with one corner moved is caught", not _same(changed, load(Rubble.CHAINED % names[0])))


# The same triangles at the same places, in any order and from whichever corner.
func _same(a: Mesh, b: Mesh) -> bool:
	var one := _triangles(a)
	var two := _triangles(b)
	if one.size() != two.size():
		return false
	for i in one.size():
		for j in 3:
			if (one[i][j] as Vector3).distance_to(two[i][j]) > SAME_M:
				return false
	return true


func _triangles(mesh: Mesh) -> Array:
	var faces := mesh.get_faces()
	var out := []
	for k in range(0, faces.size(), 3):
		var corners := [faces[k].snappedf(SAME_M), faces[k + 1].snappedf(SAME_M), faces[k + 2].snappedf(SAME_M)]
		corners.sort()
		out.append(corners)
	out.sort()
	return out


# What is wrong with a mesh's [triangles, edge] rows, full detail first.
func _step_faults(rows: Array[Vector2]) -> Array[String]:
	var out: Array[String] = []
	var full := int(rows[0].x)
	if full < DetailChain.SMALL:
		return out
	if rows.size() < 3:
		out.append("%d steps under full detail, two are needed" % (rows.size() - 1))
	for i in range(1, mini(rows.size(), DetailChain.SHARES.size() + 1)):
		var most := maxf(DetailChain.LEAST, full * DetailChain.SHARES[i - 1] + 1.0)
		if rows[i].x > most:
			out.append("step %d has %d triangles, most %d" % [i, rows[i].x, most])
		# The engine keeps an edge in 32 bits.
		if rows[i].y < DetailChain.edge(i - 1, 1.0) * 0.999999:
			out.append("step %d comes at %f, not before %f" % [i, rows[i].y, DetailChain.edge(i - 1, 1.0)])
		if i > 1 and rows[i].y <= rows[i - 1].y:
			out.append("step %d's edge does not rise" % i)
	if rows.size() > DetailChain.SHARES.size() + 1:
		out.append("more steps than there are shares")
	return out


func _views() -> void:
	t.check("no batch of stones is larger than one may be", Rubble.CHUNK_M <= DetailChain.BATCH_M, "%s m, most %s m" % [Rubble.CHUNK_M, DetailChain.BATCH_M])
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % MAP))
	var stones := Rubble.new()
	root.add_child(stones)
	stones.start(MAP, false, Rubble.has_stands(park))
	var views := stones.find_children("*", "MultiMeshInstance3D", true, false)
	var drawn := 0
	for view: MultiMeshInstance3D in views:
		drawn += view.multimesh.buffer.size() / 12
	t.check("%s: stones are hung and their places can be read" % MAP, views.size() > 10 and drawn > 1000, "%d views, %d stones" % [views.size(), drawn])
	var low := _under_told(views)
	t.check("%s: every view is told the largest scale of its stones" % MAP, low.is_empty(),
		"%d of %d views under, worst [bias, scale] %s" % [low.size(), views.size(), low.slice(0, 3)])
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = BoxMesh.new()
	many.instance_count = 2
	many.buffer = PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 2, 0, 0, 0, 0, 1, 0])
	var planted := MultiMeshInstance3D.new()
	planted.multimesh = many
	planted.lod_bias = 1.0
	t.eq("planted: a view with bias 1 and a stone twice as tall is caught", _under_told([planted]).size(), 1)
	planted.lod_bias = 2.0
	t.check("the same view told 2 passes", _under_told([planted]).is_empty())
	planted.free()
	stones.free()


# [lod_bias, largest scale] of every view that is told less than it draws, the worst first. The engine
# measures a transform by its longest axis, whichever of the three that is.
func _under_told(views: Array) -> Array:
	var out := []
	for view: MultiMeshInstance3D in views:
		var buffer := view.multimesh.buffer
		var most := 0.0
		for at in range(0, buffer.size(), 12):
			for axis in 3:
				most = maxf(most, Vector3(buffer[at + axis], buffer[at + 4 + axis], buffer[at + 8 + axis]).length())
		if view.lod_bias < most * 0.9999:
			out.append([view.lod_bias, most])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] / a[0] > b[1] / b[0])
	return out


func _models() -> void:
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(KNOWN))
	var files := _glbs("res://assets")
	var family := {}
	var end := RegEx.create_from_string(STEP_END)
	for path: String in files:
		var key := _family(end, path)
		family[key] = family.get(key, 0) + 1
	var bare := {}
	var unread: Array[String] = []
	var big := 0
	for path: String in files:
		var head := _head(path)
		if head.is_empty():
			unread.append(path)
			continue
		if _most_triangles(head) <= BIG:
			continue
		big += 1
		if family[_family(end, path)] > 1 or _named_steps(head):
			continue
		var scene := load(path) as PackedScene
		if scene == null:
			unread.append(path)
			continue
		var model := scene.instantiate()
		var most := 0
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			most = maxi(most, _bare_triangles(view.mesh))
		model.free()
		if most > 0:
			bare[path.trim_prefix("res://")] = most
	t.check("every model can be read", unread.is_empty() and files.size() > 1000 and big > 100, "%d files, %d large, unread %s" % [files.size(), big, unread.slice(0, 5)])
	var wrong := _against(bare, known)
	t.check("no large model is without a chain unless it is on the list, and the list only shrinks", wrong.is_empty(),
		"%d without, %d listed\n  %s" % [bare.size(), known.size(), "\n  ".join(wrong)])
	var listed: Array = known.keys()
	var ordered := listed.duplicate()
	ordered.sort()
	t.check("the list is sorted", listed == ordered)
	t.check("planted: a new large model without a chain is caught", _against({"a.glb": 5000}, {}).size() == 1)
	t.check("planted: a listed model that grew is caught", _against({"a.glb": 5001}, {"a.glb": 5000}).size() == 1)
	t.check("planted: a row for a model that has a chain or is gone is caught", _against({}, {"a.glb": 5000}).size() == 1)
	var flat := BoxMesh.new()
	flat.subdivide_width = 40
	flat.subdivide_height = 40
	flat.subdivide_depth = 40
	var box := ArrayMesh.new()
	box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat.get_mesh_arrays())
	t.check("planted: a large mesh without steps is caught", _bare_triangles(box) > BIG, str(_bare_triangles(box)))
	t.check("names: two levels inside a file are a chain, one is not",
		_named_steps({"nodes": [{"name": "trunk_lod0"}, {"name": "trunk_lod1"}]}) and not _named_steps({"nodes": [{"name": "OreLode_01"}, {"name": "lod0"}]}))


func _against(bare: Dictionary, known: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for path: String in bare:
		if not known.has(path):
			out.append("%s: %d triangles in one mesh and no lower steps; give it a chain" % [path, bare[path]])
		elif bare[path] > int(known[path]):
			out.append("%s: grew from %d to %d triangles and still has no chain" % [path, known[path], bare[path]])
	for path: String in known:
		if not bare.has(path):
			out.append("%s: has a chain now, is small or is gone; take it off %s" % [path, KNOWN.get_file()])
	out.sort()
	return out


# The triangles of a mesh that is large and keeps more than half of them at its last step, else 0. Counted
# surface by surface: one without steps is drawn whole at any distance.
func _bare_triangles(mesh: Mesh) -> int:
	var full := 0
	var last := 0
	for surface in mesh.get_surface_count():
		var made := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
		var bytes := 4 if int(made.vertex_count) > 65535 else 2
		var indices := int(made.get("index_count", 0))
		var here := (indices if indices > 0 else int(made.vertex_count)) / 3
		var steps: Array = made.get("lods", [])
		full += here
		last += here if steps.is_empty() else (steps.back().index_data as PackedByteArray).size() / bytes / 3
	return full if full > BIG and last * 2 > full else 0


func _glbs(folder: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".glb"):
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_glbs(folder.path_join(sub)))
	return out


func _family(end: RegEx, path: String) -> String:
	return end.sub(path.get_basename(), "")


# The JSON at the head of a .glb, without loading the model.
func _head(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	file.seek(12)
	var length := file.get_32()
	file.get_32()
	var head: Variant = JSON.parse_string(file.get_buffer(length).get_string_from_utf8())
	return head if head is Dictionary else {}


func _most_triangles(head: Dictionary) -> int:
	var most := 0
	for mesh: Dictionary in head.get("meshes", []):
		var here := 0
		for part: Dictionary in mesh.primitives:
			if int(part.get("mode", 4)) == 4:
				here += int(head.accessors[int(part.get("indices", part.attributes.POSITION))].count) / 3
		most = maxi(most, here)
	return most


func _named_steps(head: Dictionary) -> bool:
	var level := RegEx.create_from_string(LOD_NAME)
	var levels := {}
	for row: Dictionary in head.get("nodes", []) + head.get("meshes", []):
		var found := level.search(String(row.get("name", "")))
		if found:
			levels[found.get_string(1)] = true
	return levels.size() > 1
