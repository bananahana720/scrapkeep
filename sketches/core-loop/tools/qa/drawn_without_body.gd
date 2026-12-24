extends SceneTree

# Lists what is drawn as if a ball could land on it and holds none: every large, flat drawn face near a way of a park is
# asked from above, and where no body lies within GAP_M of the drawing it goes on the list. A list to read, not a verdict:
# water, cloth and glass belong on it. collision_sweep.gd asks the other way round, for bodies nobody sees.
#   godot --path sketches/core-loop -s res://tools/qa/drawn_without_body.gd -- --out=FOLDER [--map=park_dam]...
# Writes one JSON file per park. A headless engine forgets where the pieces of a MultiMesh stand; those are counted as
# "unread", and a drawn run reads them.

const OffscreenWindow := preload("res://tools/offscreen_window.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parks := preload("res://src/core/park_defs.gd")
const GraphLoader := preload("res://src/world/park/park_graph.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")

const NEAR_M := 30.0
const GAP_M := 0.3
const CELL_M := 2.0
# Cells in a row or a block that make a place large: 24 square metres.
const LARGE_CELLS := 6
const FLAT := 0.8
const BALL_R := 1.0
const FAR_BEGIN_M := 10.0
const WHOLE_FRAMES := 6000

var out_dir := ""
var maps := PackedStringArray()


func _initialize() -> void:
	OffscreenWindow.apply(root)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--map="):
			maps.append(arg.trim_prefix("--map="))
		else:
			printerr("drawn_without_body: does not know %s" % arg)
			quit(2)
			return
	if out_dir.is_empty():
		printerr("drawn_without_body: pass --out=<absolute folder>")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or not game.gameplay_ready():
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var failed := false
	for def: Dictionary in Parks.DEFS:
		if not maps.is_empty() and not def["map"] in maps:
			continue
		game.run.set_max_hp(99999.0)
		if def["stage"] != 1:
			game.flow.enter_stage(def["stage"], Vector3.ZERO, false)
		if not await whole(game, def["stage"]):
			printerr("drawn_without_body: %s was not whole after %d frames, no list" % [def["map"], WHOLE_FRAMES])
			failed = true
			continue
		for i in 30:
			await physics_frame
		var ways := ways_of(GraphLoader.read("res://assets/park/%s/graph.bin" % def["map"]))
		var skip: Array[Node] = [game.player.body(), game.camera]
		var report := survey(game, ways, skip, game.ctx.terrain.height)
		var file := FileAccess.open(out_dir.path_join("%s.json" % def["map"]), FileAccess.WRITE)
		file.store_string(JSON.stringify(report, "  "))
		file.close()
		print("DRAWN %s: %d places without a body, %d drawn pieces asked, %d MultiMeshes unread" % [def["map"], report["places"].size(), report["asked"], report["unread"]])
		for place: Dictionary in report["places"].slice(0, 25):
			print("  %5.0f m2  gap %s  at %s  %s  [%s]" % [place["area_m2"], place["gap_m"], place["at"], place["what"], place["skin"]])
	game.free()
	quit(int(failed))


# Waits until all of a park is built. False when it is not after WHOLE_FRAMES, long enough for a crowded machine.
static func whole(game, stage: int) -> bool:
	for i in WHOLE_FRAMES:
		if is_whole(game, stage):
			return true
		await game.get_tree().physics_frame
	return false


static func is_whole(game, stage: int) -> bool:
	var parts := [game.world.activities, game.world.interact, game.world.rescue, game.world.contraptions.get(stage),
		game.presentation.work_machines, game.presentation.set_dressing, game.presentation.park_props]
	return parts.all(func(part): return part != null and part.is_built()) and SpillwayScenery.is_park_built(game.ctx.terrain.geometry_root(stage))


# Where a ball can get to: squares `side` metres wide with a way in them or in a neighbour, each with the lowest and the
# highest way there. What is drawn counts as near while it is no more than `side` above or below those.
class Ways:
	var side := NEAR_M
	var squares := {}

	func near(at: Vector2, y: float) -> bool:
		var span: Variant = squares.get(Vector2i((at / side).floor()))
		return span != null and y > span.x - side and y < span.y + side

	func touches(box: AABB) -> bool:
		var from := Vector2i((Vector2(box.position.x, box.position.z) / side).floor())
		var to := Vector2i((Vector2(box.end.x, box.end.z) / side).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				if squares.has(Vector2i(x, z)):
					return true
		return false


static func ways_of(graph, side := NEAR_M) -> Ways:
	var ways := Ways.new()
	ways.side = side
	var out := ways.squares
	for n in graph.node_count():
		if graph.flags(n) & GraphLoader.OPEN == 0 or not is_finite(graph.d_from[n]):
			continue
		var at: Vector3 = graph.position(n)
		var home := Vector2i((Vector2(at.x, at.z) / side).floor())
		for x in range(-1, 2):
			for z in range(-1, 2):
				var span: Vector2 = out.get(home + Vector2i(x, z), Vector2(at.y, at.y))
				out[home + Vector2i(x, z)] = Vector2(minf(span.x, at.y), maxf(span.y, at.y))
	return ways


# {places: [{what, skin, area_m2, gap_m, at}], the largest first, asked, unread, looked: {what: flat m2 near a way}}.
# `ground` gives the ground's height at (x, z).
static func survey(scene: Node3D, ways: Ways, skip: Array[Node], ground: Callable) -> Dictionary:
	var space := scene.get_world_3d().direct_space_state
	var tops := {}
	var looked := {}
	var places := []
	var asked := 0
	var unread := 0
	for view: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree() or view.layers == 0 or view.visibility_range_begin > FAR_BEGIN_M or view.get_world_3d() != scene.get_world_3d() \
				or skip.any(func(node: Node) -> bool: return node == view or node.is_ancestor_of(view)):
			continue
		var mesh: Mesh = null
		var stands: Array[Transform3D] = []
		if view is MeshInstance3D:
			mesh = view.mesh
			stands = [view.global_transform]
		elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
			mesh = view.multimesh.mesh
			stands = _pieces(view)
			unread += int(stands.is_empty() and view.multimesh.instance_count > 0)
		if mesh == null:
			continue
		for stand in stands:
			var box: AABB = stand * mesh.get_aabb()
			if box.size.x * box.size.z < LARGE_CELLS * CELL_M * CELL_M * 0.5 or not ways.touches(box):
				continue
			if not tops.has(mesh):
				tops[mesh] = mesh.get_faces()
			asked += 1
			var what := String(scene.get_path_to(view))
			var cells := _flat_cells(tops[mesh], stand, ways)
			looked[what] = looked.get(what, 0.0) + cells.size() * CELL_M * CELL_M
			for place in _bare(cells, space, ground):
				place["what"] = what
				place["skin"] = _skin(view, mesh)
				places.append(place)
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["area_m2"] > b["area_m2"])
	return {"places": places, "asked": asked, "unread": unread, "looked": looked}


# Where the pieces of a MultiMesh stand, [] when this engine cannot say.
static func _pieces(view: MultiMeshInstance3D) -> Array[Transform3D]:
	var mm := view.multimesh
	var count := mm.instance_count if mm.visible_instance_count < 0 else mini(mm.visible_instance_count, mm.instance_count)
	var numbers := mm.buffer
	if numbers.is_empty() and view.has_meta("instance_buffer"):
		numbers = view.get_meta("instance_buffer")
	var out: Array[Transform3D] = []
	if count <= 0 or numbers.size() < mm.instance_count * 12:
		return out
	var stride := floori(float(numbers.size()) / mm.instance_count)
	for i in count:
		var o := i * stride
		out.append(view.global_transform * Transform3D(Vector3(numbers[o], numbers[o + 4], numbers[o + 8]), Vector3(numbers[o + 1], numbers[o + 5], numbers[o + 9]),
			Vector3(numbers[o + 2], numbers[o + 6], numbers[o + 10]), Vector3(numbers[o + 3], numbers[o + 7], numbers[o + 11])))
	return out


# The highest flat drawn point over the middle of every CELL_M square near a way: {Vector2i: height}.
static func _flat_cells(faces: PackedVector3Array, stand: Transform3D, ways: Ways) -> Dictionary:
	var out := {}
	for i in range(0, faces.size() - 2, 3):
		var a := stand * faces[i]
		var b := stand * faces[i + 1]
		var c := stand * faces[i + 2]
		var cross := (b - a).cross(c - a)
		if absf(cross.y) < FLAT * cross.length() or cross == Vector3.ZERO:
			continue
		var low := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z))) / CELL_M
		var high := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z))) / CELL_M
		for x in range(ceili(low.x - 0.5), floori(high.x - 0.5) + 1):
			for z in range(ceili(low.y - 0.5), floori(high.y - 0.5) + 1):
				var at := (Vector2(x, z) + Vector2.ONE * 0.5) * CELL_M
				var share := Geometry3D.get_triangle_barycentric_coords(Vector3(at.x, 0.0, at.y), Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), Vector3(c.x, 0.0, c.z))
				if minf(share.x, minf(share.y, share.z)) < -0.001:
					continue
				var y := a.y * share.x + b.y * share.y + c.y * share.z
				if ways.near(at, y):
					out[Vector2i(x, z)] = maxf(out.get(Vector2i(x, z), -INF), y)
	return out


static func _bare(cells: Dictionary, space: PhysicsDirectSpaceState3D, ground: Callable) -> Array[Dictionary]:
	var bare := {}
	if cells.size() < LARGE_CELLS:
		return []
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	ray.hit_from_inside = true
	for cell: Vector2i in cells:
		var y: float = cells[cell]
		var at := (Vector2(cell) + Vector2.ONE * 0.5) * CELL_M
		# Under the ground, or with no room for a ball over it, nobody lands on it.
		if float(ground.call(at.x, at.y)) > y - GAP_M:
			continue
		ray.from = Vector3(at.x, y + BALL_R * 2.0, at.y)
		ray.to = Vector3(at.x, y - BALL_R * 20.0, at.y)
		var hit := space.intersect_ray(ray)
		var gap: float = INF if hit.is_empty() else y - hit["position"].y
		if gap > GAP_M:
			bare[cell] = gap
	var out: Array[Dictionary] = []
	while not bare.is_empty():
		var first: Vector2i = bare.keys()[0]
		var block: Array[Vector2i] = [first]
		var gaps := [bare[first]]
		bare.erase(first)
		var next := 0
		while next < block.size():
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var beside := block[next] + step
				if bare.has(beside):
					gaps.append(bare[beside])
					block.append(beside)
					bare.erase(beside)
			next += 1
		if block.size() < LARGE_CELLS:
			continue
		gaps.sort()
		var middle: float = gaps[gaps.size() >> 1]
		var where := block[block.size() >> 1]
		var spot := (Vector2(where) + Vector2.ONE * 0.5) * CELL_M
		var wide := block.any(func(c: Vector2i) -> bool: return c + Vector2i(1, 0) in block and c + Vector2i(0, 1) in block and c + Vector2i.ONE in block)
		out.append({"wide": wide, "area_m2": block.size() * CELL_M * CELL_M, "gap_m": "over 20" if middle == INF else str(snappedf(middle, 0.1)),
			"at": Vector3(spot.x, cells[where], spot.y).round()})
	return out


static func _skin(view: GeometryInstance3D, mesh: Mesh) -> String:
	var skin := view.material_override
	if skin == null and view is MeshInstance3D and mesh.get_surface_count() > 0:
		skin = view.get_active_material(0)
	elif skin == null and mesh.get_surface_count() > 0:
		skin = mesh.surface_get_material(0)
	var named := mesh.resource_path.get_file()
	if skin is ShaderMaterial and skin.shader != null:
		named += " " + skin.shader.resource_path.get_file()
	elif skin is BaseMaterial3D and skin.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		named += " see-through"
	return named.strip_edges()
