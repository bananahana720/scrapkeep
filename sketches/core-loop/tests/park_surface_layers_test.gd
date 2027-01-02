extends SceneTree
# Surface layers (park_recipes.gd surface_lifts; clip audit, 30 Oct): a wash liner and a grind line's pieces draw
# conformed to the ground or end to end, so two that overlap drew the same faces twice and z-fought (three flume canal
# liners at (-287, -250), flume siphon_span into flume_hollow_reach). surface_lifts gives each overlapping surface row
# the lowest layer no earlier overlapping one holds. Drape-fit rows are no surface rows: dam_dressing.py settles theirs.
# (a) per park, no two overlapping surface rows share a layer, every lift is a whole number of SURFACE_LAYER_M, and no
#     row stands more than MAX_LAYERS layers up (a drawn rail that far over the rail the ball rides would show);
# (b) the named overlap: the flume's main canal and butte gap liners stand on two layers (the positive control), and no
#     drape-fit row lifts;
# (c) a lone surface row and a row that is no surface take no lift;
# (d) a lifted row's drawn views stand the lift up and its collider faces stay where they were.
# (e) the two canal liners of the flume junction draw each piece of ground once (flume_works.py flush_cut; clip audit,
#     9 Nov: their steep bank faces shared planes over 22 m2 whatever the layer, because each sheet drew the whole of a
#     cell that straddled the other's edge). Their near views are placed and sampled on a 0.25 m plan grid; the cut
#     must open no slit either: where both sheets lie no grid point is bare between two drawn ones 0.25 m to each side.
# (f) a drawn lining has no body, so one that hangs over the ground is a floor the ball falls through to the eye: in the
#     booted flume every corner and every middle of its triangles stands at most HANG_M over the ground that holds the
#     ball and no more than SUNK_M under it, by the height field and by a ray onto the ground's own bodies. Planted:
#     gap_wash drawn again, and all linings over a ground 1 m lower and 1 m higher. Every park: scripts/lib/linings.mjs.
#     The same for the granite under a deck in the sky: rock less than FLOOR_M under the rim looks like floor, so ground at
#     its height lies within REACH_M of every corner and middle of its triangles. Planted: that rock pushed out by 1 m.
# Evidence limit: placement data, placed rows and the height field (drawn cliff rock is not ground); the look is stills.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CliffBake := preload("res://tools/park_cliff_bake.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")

const PARKS := ["dam", "flume", "pit", "sinkhole", "islands", "crown"]
const MAX_LAYERS := 3
const FLUME_STAGE := 2
# The builder allows 0.12 m; a centimetre for rounding, and one lift where two linings meet (surface_lifts).
const HANG_M := 0.13 + ParkRecipes.SURFACE_LAYER_M
const SUNK_M := 0.05
const RAY_EVERY := 23
# A lining's corners lie on the sides of the ground's squares, where a ray can slip between two triangles. A hole is
# still there this far to the side.
const BESIDE_SEAM := Vector3(0.0013, 0.0, 0.0007)
## Decks that tools/park_crags.py ends flush with the ground (FLUSH there): the park row, and its park.
const FLUSH_DECKS := {"net_bowl_deck": "islands"}
const FLOOR_M := 3.0
const REACH_M := 0.5
## The rock read lies this near the rim, and its rim is the nearest ground of the deck, at most so many cells of 2 m away.
const BAND_M := 12.0
const RIM_CELLS := 7
const SKY_Y := preload("res://src/world/park/crag_shape.gd").SKY_Y

var _t := T.new("park_surface_layers_test")


func _initialize() -> void:
	call_deferred("_run")


func _park(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_%s.json" % name))


func _index(rows: Array, id: String) -> int:
	for i in rows.size():
		if String(rows[i].get("id", "")) == id:
			return i
	return -1


func _run() -> void:
	var step := ParkRecipes.SURFACE_LAYER_M
	for name: String in PARKS:
		var rows := ParkRecipes.placed_rows(_park(name))
		var lifts := ParkRecipes.surface_lifts(rows)
		var surfaces: Array[int] = []
		for i in rows.size():
			if ParkRecipes.is_surface(rows[i]) and rows[i].has("size"):
				surfaces.append(i)
		var shared := 0
		var odd := 0
		for a in surfaces.size():
			var la := float(lifts.get(surfaces[a], 0.0))
			odd += 0 if absf(la / step - roundf(la / step)) < 0.001 else 1
			for b in range(a + 1, surfaces.size()):
				var meet := ParkRecipes._rects_meet(ParkRecipes._footprint(rows[surfaces[a]], ParkRecipes.SURFACE_MARGIN_M),
					ParkRecipes._footprint(rows[surfaces[b]], ParkRecipes.SURFACE_MARGIN_M))
				if meet and absf(la - float(lifts.get(surfaces[b], 0.0))) < 0.001:
					shared += 1
		print("park_surface_layers_test: %s %d surface rows, %d lifted" % [name, surfaces.size(), lifts.size()])
		_t.check("(a) %s: no two overlapping surface rows share a layer" % name, shared == 0, "%d pairs" % shared)
		_t.check("(a) %s: every lift is whole layers" % name, odd == 0, "%d off" % odd)
		var top := 0.0
		var draped := 0
		for i: int in lifts:
			top = maxf(top, float(lifts[i]))
			draped += 1 if ParkRecipes.fits_drape(rows[i]) else 0
		_t.check("(a) %s: the top layer is at most %d (%.3f m)" % [name, MAX_LAYERS, top], top <= MAX_LAYERS * step + 0.0001)
		_t.check("(b) %s: no drape-fit row lifts" % name, draped == 0, "%d lift" % draped)
		var plain := rows.filter(func(r: Dictionary) -> bool: return not ParkRecipes.is_surface(r))
		var stray := 0
		for i: int in lifts:
			stray += 0 if ParkRecipes.is_surface(rows[i]) else 1
		_t.check("(c) %s: only surface rows lift (%d other rows)" % [name, plain.size()], stray == 0)
		if name == "flume":
			var liners := ["main_canal", "butte_gap"].map(func(id: String) -> float: return float(lifts.get(_index(rows, id), 0.0)))
			_t.check("(b) the flume's two junction liners stand on two layers %s" % str(liners), liners[0] != liners[1])
	var lone := [{"id": "lone", "element": "flow_line", "recipe": "liner_lone", "at": [0, 0], "size": [40, 3, 10], "yaw_deg": 0}]
	_t.eq("(c) a lone surface row takes no lift", ParkRecipes.surface_lifts(lone), {})
	# (d) One real grind line (it carries its own collider) placed with and without a lift.
	var rows := ParkRecipes.placed_rows(_park("flume"))
	var row: Dictionary = rows[_index(rows, "weir_intake")]
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var base := Node3D.new()
	var lifted := Node3D.new()
	root.add_child(base)
	root.add_child(lifted)
	var a := ParkRecipes.place_row(row, base, flat)
	var b := ParkRecipes.place_row(row, lifted, flat, Callable(), [], null, step)
	var views := 0
	var off := 0
	for view: MeshInstance3D in a.find_children("*", "MeshInstance3D", true, false):
		var twin := b.get_node_or_null(a.get_path_to(view)) as MeshInstance3D
		views += 1
		off += 0 if twin != null and absf(twin.global_position.y - view.global_position.y - step) < 0.0001 else 1
	_t.check("(d) every drawn view stands the lift up (%d views)" % views, views > 0 and off == 0, "%d off" % off)
	var moved := 0
	var mine := a.find_children("*", "CollisionShape3D", true, false)
	var theirs := b.find_children("*", "CollisionShape3D", true, false)
	var shapes := mine.size()
	moved += absi(theirs.size() - shapes)
	for k in mini(shapes, theirs.size()):
		moved += 0 if (theirs[k] as Node3D).global_transform.is_equal_approx((mine[k] as Node3D).global_transform) else 1
	_t.check("(d) the collider stays (%d shapes)" % shapes, shapes > 0 and moved == 0, "%d moved" % moved)
	base.free()
	lifted.free()
	_check_junction(rows, flat)
	for deck: String in FLUSH_DECKS:
		_check_rim(deck, FLUSH_DECKS[deck])
	await _check_linings_on_ground()
	quit(_t.verdict())


func _check_linings_on_ground() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.player.source = Intent.Scripted.new()
	game.ctx.calm = true
	game.flow.force_warden = false
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(FLUME_STAGE, Vector3.ZERO, false)
	var waited := 0
	while waited < 6000 and not (game.ctx.terrain.rows_ready(FLUME_STAGE) and game.ctx.terrain.is_ready(FLUME_STAGE) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 60:
		await process_frame
	var ground := Callable(game.ctx.terrain, "height")
	var park := _park("flume")
	var linings := _linings(game)
	var rowed := ParkRecipes.placed_rows(park).map(func(r: Dictionary) -> String: return String(r.recipe)).filter(
		func(recipe: String) -> bool: return recipe.begins_with("liner_"))
	_t.check("(f) every lining row of the flume is drawn and measured (%d of %d)" % [linings.size(), rowed.size()],
		not rowed.is_empty() and linings.size() == rowed.size() and rowed.all(func(n: String) -> bool: return linings.has(n)), str(linings.keys()))
	var off := _off_ground(linings, ground)
	_t.check("(f) every lining lies on the ground, at most %.2f m over it" % HANG_M, off.is_empty(), str(off))
	for metres: float in [-1.0, 1.0]:
		var moved := _off_ground(linings, func(x: float, z: float) -> float: return float(ground.call(x, z)) + metres)
		_t.check("(f) planted: a ground %+.0f m elsewhere is caught under all of them" % metres, moved.size() == linings.size(), str(moved.keys()))
	_check_solid(game, linings)
	var holder := Node3D.new()
	root.add_child(holder)
	var gap: Dictionary = park.park_rows[_index(park.park_rows, "gap_wash")].duplicate()
	gap.recipe = "liner_gap_wash"
	ParkRecipes.place_row(gap, holder, ground)
	var planted := _off_ground(_linings(holder), ground)
	_t.check("(f) planted: gap_wash drawn again is caught", planted.keys() == ["liner_gap_wash"], str(planted))
	holder.free()


# {lining name: the corners and the middle of every drawn triangle, in the world} for the linings drawn under `under`.
func _linings(under: Node) -> Dictionary:
	var out := {}
	for view: MeshInstance3D in under.find_children("*", "MeshInstance3D", true, false):
		var path := "" if view.mesh == null else view.mesh.resource_path
		if not path.contains("/liner_") or path.contains("_detail"):
			continue
		var points := PackedVector3Array()
		var faces := view.global_transform * view.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			points.append_array([faces[i], faces[i + 1], faces[i + 2], (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0])
		var lining := path.get_file().get_slice(".glb", 0)
		var all: PackedVector3Array = out.get(lining, PackedVector3Array())
		all.append_array(points)
		out[lining] = all
	return out


# {lining name: its highest and lowest gap and how many points are off} for the linings that do not lie on `ground`.
func _off_ground(linings: Dictionary, ground: Callable) -> Dictionary:
	var out := {}
	for lining: String in linings:
		var high := -INF
		var low := INF
		var bad := 0
		for at: Vector3 in linings[lining]:
			var gap := at.y - float(ground.call(at.x, at.z))
			high = maxf(high, gap)
			low = minf(low, gap)
			bad += 1 if gap > HANG_M or gap < -SUNK_M else 0
		if bad > 0:
			out[lining] = "%.2f to %.2f m, %d of %d points off" % [low, high, bad, linings[lining].size()]
	return out


func _check_solid(_game: Node, linings: Dictionary) -> void:
	var space := root.world_3d.direct_space_state
	for lining: String in linings:
		var points: PackedVector3Array = linings[lining]
		var high := -INF
		var low := INF
		var missed := 0
		var seen := 0
		for i in range(0, points.size(), RAY_EVERY):
			var hit := _ground_under(space, points[i])
			if hit.is_empty():
				hit = _ground_under(space, points[i] + BESIDE_SEAM)
			seen += 1
			if hit.is_empty():
				missed += 1
				continue
			high = maxf(high, points[i].y - hit.position.y)
			low = minf(low, points[i].y - hit.position.y)
		_t.check("(f) %s lies on what holds the ball: %.2f to %.2f m over it at %d points" % [lining, low, high, seen],
			seen > 100 and missed == 0 and high <= HANG_M and low >= -SUNK_M, "%d points without ground" % missed)


func _ground_under(space: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 12.0)
	var hit := space.intersect_ray(ray)
	while not hit.is_empty() and not String(hit.collider.name).begins_with("Tile"):
		ray.exclude = ray.exclude + [hit.rid]
		hit = space.intersect_ray(ray)
	return hit


func _check_rim(deck: String, name: String) -> void:
	var park := _park(name)
	var row: Dictionary = park.park_rows[_index(park.park_rows, deck)]
	var middle := Vector2(row.at[0], row.at[1])
	var dir := "res://assets/park/park_%s" % name
	var heights: PackedFloat32Array = CliffBake.read_ground(dir).heights
	var pack: Resource = load(dir + "/cliffs.res")
	var tiles: Array = pack.get_meta(&"tiles")
	var places: PackedVector3Array = pack.get_meta(&"places")
	var rock := PackedVector3Array()
	for k in tiles.size():
		var faces: PackedVector3Array = Transform3D(Basis.IDENTITY, places[k]) * (tiles[k] as Mesh).get_faces()
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if absf(Vector2(a.x, a.z).distance_to(middle) - float(row.size[0]) * 0.5) < BAND_M:
				rock.append_array([a, b, c, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5, (a + b + c) / 3.0])
	var off := _past_ground(rock, heights)
	_t.check("(f) %s: rock that looks like floor lies where the ground holds a ball (%d points)" % [deck, off.seen], off.seen > 5000 and off.bad == 0,
		"%d points off, first %s" % [off.bad, off.first])
	for i in rock.size():
		var out := (Vector2(rock[i].x, rock[i].z) - middle).normalized()
		rock[i] += Vector3(out.x, 0.0, out.y)
	var planted := _past_ground(rock, heights)
	_t.check("(f) planted: %s with its rock a metre further out is caught" % deck, planted.bad > 500, "%d points off" % planted.bad)


# Points of `rock` less than FLOOR_M under the nearest rim, and those with no ground at their height within REACH_M.
func _past_ground(rock: PackedVector3Array, heights: PackedFloat32Array) -> Dictionary:
	var out := {"seen": 0, "bad": 0, "first": Vector3.ZERO}
	var rims := {}
	for at: Vector3 in rock:
		var cell := Vector2i(((Vector2(at.x, at.z) + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).round())
		if not rims.has(cell):
			var rim := -INF
			var nearest := INF
			for j in range(cell.y - RIM_CELLS, cell.y + RIM_CELLS + 1):
				for i in range(cell.x - RIM_CELLS, cell.x + RIM_CELLS + 1):
					var far := Vector2(i, j).distance_to(cell)
					if heights[j * CliffShape.SIDE + i] > SKY_Y and far < nearest:
						nearest = far
						rim = heights[j * CliffShape.SIDE + i]
			rims[cell] = rim
		if at.y < float(rims[cell]) - FLOOR_M:
			continue
		out.seen += 1
		var here := Vector2(at.x, at.z)
		var held := _solid_height(heights, here) >= at.y - HANG_M
		for turn in 16:
			if held:
				break
			held = _solid_height(heights, here + Vector2.from_angle(turn * TAU / 16.0) * REACH_M) >= at.y - HANG_M
		if not held:
			if out.bad == 0:
				out.first = at
			out.bad += 1
	return out


# The solid ground: every cell of the grid is two triangles that meet between its +x and its +z corner.
func _solid_height(heights: PackedFloat32Array, at: Vector2) -> float:
	var on := ((at + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).clampf(0.0, CliffShape.SIDE - 1.001)
	var k := int(on.y) * CliffShape.SIDE + int(on.x)
	var u := on.x - int(on.x)
	var v := on.y - int(on.y)
	var b := heights[k + 1]
	var c := heights[k + CliffShape.SIDE]
	if u + v <= 1.0:
		return heights[k] + u * (b - heights[k]) + v * (c - heights[k])
	var d := heights[k + CliffShape.SIDE + 1]
	return d + (1.0 - u) * (c - d) + (1.0 - v) * (b - d)


# (e) Plan grid points under the drawn near view of more than one of the junction's liners, and bare points between
# two drawn ones where both sheets lie (a slit the cut between them left open; elsewhere an outline may be ragged, as
# where a lining breaks off under the rock). `seen` takes a point inside a triangle, `covered` also one on its edge.
func _check_junction(rows: Array, ground: Callable) -> void:
	const GRID := 0.25
	const DOUBLED_MAX_M2 := 0.125
	const HAIR_M := 0.01               # two outlines on one seam may differ by rounding
	const SHEET_MARGIN := 3.0          # flume_works.py MARGIN: a flush sheet reaches this far past its lane
	var holder := Node3D.new()
	root.add_child(holder)
	var seen := {}
	var covered := {}
	var sheets: Array = []            # per liner [world to row, half width, half length] of its sheet, a grid step in
	var ids := ["main_canal", "butte_gap"]
	var found := ids.map(func(id): return _index(rows, id))
	_t.check("(e) the flume has its two junction liners", found.min() >= 0, str(found))
	if found.min() < 0:
		holder.free()
		return
	for k in ids.size():
		var placed := ParkRecipes.place_row(rows[found[k]], holder, ground)
		var size: Array = rows[found[k]]["size"]
		sheets.append([placed.global_transform.affine_inverse(), float(size[2]) * 0.5 + SHEET_MARGIN - GRID, float(size[0]) * 0.5 + SHEET_MARGIN - GRID])
		for view: MeshInstance3D in placed.find_children("*", "MeshInstance3D", true, false):
			if view.visibility_range_begin > 0.0 or view.mesh == null:
				continue
			for surface in view.mesh.get_surface_count():
				var arrays := view.mesh.surface_get_arrays(surface)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var index = arrays[Mesh.ARRAY_INDEX]
				var count: int = index.size() if index != null and index.size() > 0 else verts.size()
				for t in range(0, count, 3):
					var p: Array[Vector2] = []
					for c in 3:
						var w := view.global_transform * verts[index[t + c] if index != null and index.size() > 0 else t + c]
						p.append(Vector2(w.x, w.z))
					var d := (p[1].y - p[2].y) * (p[0].x - p[2].x) + (p[2].x - p[1].x) * (p[0].y - p[2].y)
					if absf(d) < 1.0e-9:
						continue
					var longest := maxf(p[0].distance_to(p[1]), maxf(p[1].distance_to(p[2]), p[2].distance_to(p[0])))
					for gx in range(ceili(minf(p[0].x, minf(p[1].x, p[2].x)) / GRID), floori(maxf(p[0].x, maxf(p[1].x, p[2].x)) / GRID) + 1):
						for gz in range(ceili(minf(p[0].y, minf(p[1].y, p[2].y)) / GRID), floori(maxf(p[0].y, maxf(p[1].y, p[2].y)) / GRID) + 1):
							var q := Vector2(gx * GRID, gz * GRID)
							var u := ((p[1].y - p[2].y) * (q.x - p[2].x) + (p[2].x - p[1].x) * (q.y - p[2].y)) / d
							var v := ((p[2].y - p[0].y) * (q.x - p[2].x) + (p[0].x - p[2].x) * (q.y - p[2].y)) / d
							var least := minf(u, minf(v, 1.0 - u - v))
							var key := Vector2i(gx, gz)
							if least > 1.0e-4:
								seen[key] = int(seen.get(key, 0)) | (1 << k)
							if least * absf(d) > -HAIR_M * longest:
								covered[key] = true
	var drawn := [0, 0]
	var doubled := 0
	for key: Vector2i in seen:
		var mask: int = seen[key]
		for k in ids.size():
			drawn[k] += 1 if mask & (1 << k) else 0
		doubled += 1 if mask & (mask - 1) else 0
	var area := doubled * GRID * GRID
	var slits: Array[Vector2] = []
	for key: Vector2i in covered:
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if covered.has(key + step) or not covered.has(key + step * 2):
				continue
			var bare := Vector2(key + step) * GRID
			if sheets.all(func(sheet: Array) -> bool:
				var local: Vector3 = sheet[0] * Vector3(bare.x, 0.0, bare.y)
				return absf(local.x) < sheet[1] and absf(local.z) < sheet[2]):
				slits.append(bare)
	print("park_surface_layers_test: junction liners drawn %s grid points, %d under two (%.2f m2), %d bare between two drawn" % [str(drawn), doubled, area, slits.size()])
	_t.check("(e) each junction liner draws a near view", drawn.min() > 1000, str(drawn))
	_t.check("(e) the junction's liners draw each piece of ground once (at most %.3f m2 doubled)" % DOUBLED_MAX_M2, area <= DOUBLED_MAX_M2, "%.2f m2" % area)
	_t.check("(e) the cut opens no slit between the junction's liners", slits.is_empty(), "%d grid points %s" % [slits.size(), str(slits)])
	holder.free()
