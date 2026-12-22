extends SceneTree

# Rule: no two drawn rock faces lie closer than 1 m in front of each other over more than
# a few square metres. Walls drawn twice flicker, and hide which of the two is solid.
# Compares every rock model of a park with its drawn walls (src/world/park/cliff_skin.gd).
# A copy of one of the wall's own tiles, 0.4 m further out, must be caught.

const T := preload("res://tests/support/t.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")
const CLOSE_M := 1.0
const FEW_M2 := 6.0
const STEP_M := 0.7
const COARSE_M := 4.0
# Steel, plants, water and cloth may lie against a wall.
const ROCK_NAMES := ["rock", "stone", "bank", "cliff", "scree", "shale", "strata", "shelf", "bluff", "talus"]

var t := T.new("rock_doubled_test")
var _spots := {}
var _coarse := {}
var _rows: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map_id: String in ParkBake.ALL_MAPS:
		if not CliffSkin.has_bake(map_id):
			continue
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
		var pack: Resource = load("res://assets/park/%s/cliffs.res" % map_id)
		var tiles: Array = pack.get_meta(&"tiles")
		var places: PackedVector3Array = pack.get_meta(&"places")
		_forget()
		_gather_models(map_id, park)
		var twice := _doubled(tiles, places)
		for owner: String in twice:
			print("  %s: %.0f m2 twice" % [owner, twice[owner]])
		t.check("%s: no rock model lies against the drawn walls" % map_id, twice.is_empty(), "%d models, %d rock spots measured" % [twice.size(), _rows.size()])
		_forget()
		var most := 0
		for i in tiles.size():
			if tiles[i].get_faces().size() > tiles[most].get_faces().size():
				most = i
		_add_mesh("planted", tiles[most], Transform3D(Basis.IDENTITY, places[most]), 0.4)
		t.check("%s: a second wall 0.4 m in front is caught" % map_id, not _doubled(tiles, places).is_empty())
	quit(t.verdict())


func _forget() -> void:
	_spots.clear()
	_coarse.clear()
	_rows.clear()


func _gather_models(map_id: String, park: Dictionary) -> void:
	var shape := CliffShape.new(Bake.read_ground("res://assets/park/" + map_id), CliffShape.ROCKS.sandstone, 1)
	var ground := func(x: float, z: float) -> float:
		shape.stand_at(x, z)
		return shape.h
	var rows := ParkRecipes.Placer.new()
	root.add_child(rows)
	rows.start(park, ground, func(_a = null, _b = null, _c = null, _d = null): return null, false)
	_add_tree(rows)
	rows.free()
	for relief: Dictionary in Spillway.relief_rows(map_id, String(park["landmark"]["recipe"])):
		var works: Node = load(relief.path).instantiate()
		root.add_child(works)
		_add_tree(works, String(relief.path).get_file())
		works.free()


func _add_tree(top: Node, label := "") -> void:
	for view: Node in top.find_children("*", "GeometryInstance3D", true, false):
		if not (view as Node3D).is_visible_in_tree():
			continue
		var name_of := label if not label.is_empty() else String(top.get_path_to(view))
		if view is MeshInstance3D and view.mesh != null:
			_add_mesh(name_of, view.mesh, view.global_transform, 0.0, view)
		elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh != null:
			for i in view.multimesh.instance_count:
				_add_mesh(name_of, view.multimesh.mesh, view.global_transform * view.multimesh.get_instance_transform(i))


func _add_mesh(owner: String, mesh: Mesh, at: Transform3D, push := 0.0, view: MeshInstance3D = null) -> void:
	for surface in mesh.get_surface_count():
		var paint: Material = view.get_active_material(surface) if view != null else mesh.surface_get_material(surface)
		var source := mesh.surface_get_material(surface)
		var called := (_name_of(paint) + " " + _name_of(source)).to_lower()
		if source == null or source.resource_name.is_empty():
			called += " " + owner.to_lower()
		if owner != "planted" and not ROCK_NAMES.any(func(word: String) -> bool: return called.contains(word)):
			continue
		_each_spot(mesh, surface, at, false, func(p: Vector3, n: Vector3, m2: float) -> void:
			var spot := p + n * push
			var key := Vector3i((spot / CLOSE_M).floor())
			if not _spots.has(key):
				_spots[key] = PackedInt32Array()
			_spots[key].append(_rows.size())
			_coarse[Vector3i((spot / COARSE_M).floor())] = true
			_rows.append([spot, n, m2, owner + " / " + _name_of(source), false]))


static func _name_of(paint: Material) -> String:
	return "" if paint == null else paint.resource_name + " " + paint.resource_path.get_file()


# Points STEP_M apart over every face that is no floor.
func _each_spot(mesh: Mesh, surface: int, at: Transform3D, only_near: bool, take: Callable) -> void:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	for f in range(0, index.size(), 3):
		var a := points[index[f]]
		var b := points[index[f + 1]]
		var c := points[index[f + 2]]
		if only_near and not _is_near((a + b + c) / 3.0, a):
			continue
		var cross := (c - a).cross(b - a)
		var area := cross.length() * 0.5
		if area < 0.0001:
			continue
		var n := cross / (area * 2.0)
		if absf(n.y) > 0.8:
			continue
		var cuts := clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP_M), 1, 60)
		var share := area / (cuts * (cuts + 1) / 2.0)
		for i in cuts:
			for j in cuts - i:
				var u := (i + 0.333) / cuts
				var v := (j + 0.333) / cuts
				take.call(a + (b - a) * u + (c - a) * v, n, share)


func _is_near(middle: Vector3, corner: Vector3) -> bool:
	for p: Vector3 in [middle, corner]:
		var cell := Vector3i((p / COARSE_M).floor())
		for dz in range(-1, 2):
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if _coarse.has(cell + Vector3i(dx, dy, dz)):
						return true
	return false


func _doubled(tiles: Array, places: PackedVector3Array) -> Dictionary:
	for i in tiles.size():
		_each_spot(tiles[i], 0, Transform3D(Basis.IDENTITY, places[i]), true, func(p: Vector3, n: Vector3, _m2: float) -> void:
			var cell := Vector3i((p / CLOSE_M).floor())
			for dz in range(-1, 2):
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						for at: int in _spots.get(cell + Vector3i(dx, dy, dz), PackedInt32Array()):
							var row: Array = _rows[at]
							if row[4] or n.dot(row[1]) < 0.7:
								continue
							var off: Vector3 = row[0] - p
							var ahead := off.dot(n)
							if absf(ahead) < CLOSE_M and (off - n * ahead).length() < STEP_M:
								row[4] = true)
	var twice := {}
	for row: Array in _rows:
		if row[4]:
			twice[row[3]] = twice.get(row[3], 0.0) + row[2]
	for owner: String in twice.keys():
		if twice[owner] < FEW_M2:
			twice.erase(owner)
	return twice
