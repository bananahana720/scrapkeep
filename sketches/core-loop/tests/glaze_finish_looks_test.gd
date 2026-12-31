extends SceneTree
# guards: src/world/contraptions.gd _step_glaze_job

# Ensures every `glaze` contraption row across all parks names a finish with a
# registered visual look in Contraptions.GLAZE_FINISHES, and proves the check
# fails on a planted bad row. The Islands' cloths also say in metres where every
# point lies, so their pattern keeps its size however wide a strip is.

const Contraptions := preload("res://src/world/contraptions.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PARK_DIR := "res://src/world/park"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _row_has_look(row: Dictionary) -> bool:
	var finish := String(row.get("finish", ""))
	if not Contraptions.GLAZE_FINISHES.has(finish):
		return false
	return Contraptions.glaze_material_for(finish) != null


func _run() -> void:
	# Planted fault proof: an unknown finish MUST be rejected.
	var planted := {"id": "planted_glaze", "kind": "glaze", "finish": "unauthored_obsidian_wax", "sheen": true}
	_check(not _row_has_look(planted), "planted fault: glaze row with unknown finish is caught")

	var checked := 0
	var saw_sinkhole := false
	var saw_islands := false
	var files := DirAccess.get_files_at(PARK_DIR)
	files.sort()
	for f in files:
		if not (f.begins_with("park_") and f.ends_with(".json")):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(PARK_DIR.path_join(f)))
		if not (data is Dictionary):
			continue
		for row in data.get("contraption_rows", []):
			if not (row is Dictionary) or String(row.get("kind", "")) != "glaze":
				continue
			checked += 1
			var rid := String(row.get("id", ""))
			var finish := String(row.get("finish", ""))
			_check(_row_has_look(row), "%s:%s finish '%s' has a registered glaze look" % [f, rid, finish])
			_check(bool(row.get("sheen", false)), "%s:%s has sheen enabled" % [f, rid])
			if f == "park_sinkhole.json" and rid == "tube_glaze":
				saw_sinkhole = (finish == "bore")
			if f == "park_islands.json" and rid == "lookout_slipstream":
				saw_islands = (finish == "wind")

	_check(checked >= 4, "checked at least 4 glaze rows across parks (saw %d)" % checked)
	_check(saw_sinkhole, "park_sinkhole tube_glaze uses finish 'bore'")
	_check(saw_islands, "park_islands lookout_slipstream uses finish 'wind'")
	_cloths_in_metres()
	print("glaze_finish_looks_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)


# What the shader is told in UV2: metres to the nearest edge, metres across from the middle line.
func _cloths_in_metres() -> void:
	var map := ParkMap.new(PARK_DIR.path_join("park_islands.json"))
	map.contraptions = map.contraptions.filter(func(spec: Dictionary) -> bool: return spec["kind"] == "glaze")
	var works := Contraptions.new()
	root.add_child(works)
	works.setup(map, func(x: float, z: float, up: float) -> Vector3: return Vector3(x, up, z), 14.0, 26.0)
	var bands := works.get_children().filter(func(node: Node) -> bool: return node.has_meta("glaze_finish"))
	_check(bands.size() == map.contraptions.size() and not bands.is_empty(), "every cloth of the Islands is laid (%d)" % bands.size())
	for spec: Dictionary in map.contraptions:
		var strip: Array = spec["strips"][0]
		var middle := Vector2(strip[0], strip[1])
		var along := Vector2(sin(deg_to_rad(strip[2])), cos(deg_to_rad(strip[2])))
		var off := INF
		for band: MeshInstance3D in bands:
			off = minf(off, _worst_metres(band.mesh.surface_get_arrays(0), middle, along, strip[3] * 0.5, strip[5]))
		_check(off < 0.01, "%s: seams, arrows and rope are measured in metres (off by %.3f m)" % [spec["id"], off])
	var planted: Array = bands[0].mesh.surface_get_arrays(0)
	for i in planted[Mesh.ARRAY_TEX_UV2].size():
		planted[Mesh.ARRAY_TEX_UV2][i].y = planted[Mesh.ARRAY_TEX_UV][i].x
	var first: Array = map.contraptions[0]["strips"][0]
	_check(_worst_metres(planted, Vector2(first[0], first[1]), Vector2(sin(deg_to_rad(first[2])), cos(deg_to_rad(first[2]))), first[3] * 0.5, first[5]) > 1.0,
		"planted fault: a cloth measured in shares of its width is caught")
	works.queue_free()


func _worst_metres(mesh: Array, middle: Vector2, along: Vector2, half_long: float, half_wide: float) -> float:
	var worst := 0.0
	var side := Vector2(along.y, -along.x)
	for i in mesh[Mesh.ARRAY_VERTEX].size():
		var at := Vector2(mesh[Mesh.ARRAY_VERTEX][i].x, mesh[Mesh.ARRAY_VERTEX][i].z) - middle
		var told: Vector2 = mesh[Mesh.ARRAY_TEX_UV2][i]
		var to_edge := minf(half_wide - absf(at.dot(side)), half_long - absf(at.dot(along)))
		worst = maxf(worst, maxf(absf(told.x - to_edge), absf(absf(told.y) - absf(at.dot(side)))))
	return worst
