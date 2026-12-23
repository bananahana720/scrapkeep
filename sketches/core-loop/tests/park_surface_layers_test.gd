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
#     must open no slit either: inside a sheet no grid point is bare between two drawn ones 0.25 m to each side,
#     apart from the points named in OPEN_SLITS.
# (f) a drawn lining has no collision, so one that hangs over the ground is a floor the ball falls through to the eye:
#     every lining the booted flume draws has 95 % of its points no more than 0.5 m over the ground. The ones that do
#     not yet are named in OPEN_LINERS, so that none can join them unnoticed. Planted: gap_wash drawn again is caught.
# Evidence limit: placement data, placed rows and the height field (drawn cliff rock is not ground); the look is stills.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const PARKS := ["dam", "flume", "pit", "sinkhole", "islands", "crown"]
const MAX_LAYERS := 3
## Bare points between the junction's liners that are known and still open. Any other one turns the check red.
## (-299, -254): both sheets were cut around the gap wash's, which is no longer drawn. Repair by 24 December 2026.
const OPEN_SLITS := [Vector2(-299.0, -254.0)]
const FLUME_STAGE := 2
const HANG_M := 0.5
const ON_GROUND_SHARE := 0.95
const OPEN_LINERS := ["liner_butte_gap", "liner_lateral_canal", "liner_main_canal", "liner_wasteway_chute", "liner_weir_chute"]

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
	var shares := _on_ground(game, ground)
	var rowed := ParkRecipes.placed_rows(park).map(func(r: Dictionary) -> String: return String(r.recipe)).filter(
		func(recipe: String) -> bool: return recipe.begins_with("liner_"))
	_t.check("(f) every lining row of the flume is drawn and measured (%d of %d)" % [shares.size(), rowed.size()],
		not rowed.is_empty() and shares.size() == rowed.size() and rowed.all(func(n: String) -> bool: return shares.has(n)), str(shares.keys()))
	_t.check("(f) every lining named as open is still drawn", OPEN_LINERS.all(func(n: String) -> bool: return shares.has(n)), str(OPEN_LINERS))
	var hanging := _hanging(shares)
	_t.check("(f) no other lining hangs over the ground", hanging.is_empty(),
		str(hanging.map(func(n: String) -> String: return "%s: %.0f %% within %.1f m" % [n, 100.0 * float(shares[n]), HANG_M])))
	var holder := Node3D.new()
	root.add_child(holder)
	var gap: Dictionary = park.park_rows[_index(park.park_rows, "gap_wash")].duplicate()
	gap.recipe = "liner_gap_wash"
	ParkRecipes.place_row(gap, holder, ground)
	var planted := _hanging(_on_ground(holder, ground))
	_t.check("(f) planted: gap_wash drawn again is caught", planted == ["liner_gap_wash"], str(planted))
	holder.free()


# {lining name: the share of its drawn points no more than HANG_M over the ground} for the linings drawn under `under`.
func _on_ground(under: Node, ground: Callable) -> Dictionary:
	var shares := {}
	for view: MeshInstance3D in under.find_children("*", "MeshInstance3D", true, false):
		var path := "" if view.mesh == null else view.mesh.resource_path
		if not path.contains("/liner_") or path.contains("_detail"):
			continue
		var faces := view.mesh.get_faces()
		var near := 0
		for v: Vector3 in faces:
			var at := view.global_transform * v
			near += 1 if at.y - float(ground.call(at.x, at.z)) <= HANG_M else 0
		var lining := path.get_file().get_slice(".glb", 0)
		shares[lining] = minf(float(shares.get(lining, 1.0)), float(near) / maxi(faces.size(), 1))
	return shares


func _hanging(shares: Dictionary) -> Array:
	return shares.keys().filter(func(n: String) -> bool: return float(shares[n]) < ON_GROUND_SHARE and not OPEN_LINERS.has(n))


# (e) Plan grid points under the drawn near view of more than one of the junction's liners, and bare points between
# two drawn ones inside a liner's sheet (a slit a cut left open; outside every sheet the ground between two outlines is
# meant to show). `seen` takes a point inside a triangle, `covered` also one on its edge.
func _check_junction(rows: Array, ground: Callable) -> void:
	const GRID := 0.25
	const DOUBLED_MAX_M2 := 0.125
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
					for gx in range(ceili(minf(p[0].x, minf(p[1].x, p[2].x)) / GRID), floori(maxf(p[0].x, maxf(p[1].x, p[2].x)) / GRID) + 1):
						for gz in range(ceili(minf(p[0].y, minf(p[1].y, p[2].y)) / GRID), floori(maxf(p[0].y, maxf(p[1].y, p[2].y)) / GRID) + 1):
							var q := Vector2(gx * GRID, gz * GRID)
							var u := ((p[1].y - p[2].y) * (q.x - p[2].x) + (p[2].x - p[1].x) * (q.y - p[2].y)) / d
							var v := ((p[2].y - p[0].y) * (q.x - p[2].x) + (p[0].x - p[2].x) * (q.y - p[2].y)) / d
							var least := minf(u, minf(v, 1.0 - u - v))
							var key := Vector2i(gx, gz)
							if least > 1.0e-4:
								seen[key] = int(seen.get(key, 0)) | (1 << k)
							if least > -1.0e-4:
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
			for sheet in sheets:
				var local: Vector3 = sheet[0] * Vector3(bare.x, 0.0, bare.y)
				if absf(local.x) < sheet[1] and absf(local.z) < sheet[2]:
					if not OPEN_SLITS.any(func(open: Vector2) -> bool: return open.is_equal_approx(bare)):
						slits.append(bare)
					break
	print("park_surface_layers_test: junction liners drawn %s grid points, %d under two (%.2f m2), %d bare between two drawn" % [str(drawn), doubled, area, slits.size()])
	_t.check("(e) each junction liner draws a near view", drawn.min() > 1000, str(drawn))
	_t.check("(e) the junction's liners draw each piece of ground once (at most %.3f m2 doubled)" % DOUBLED_MAX_M2, area <= DOUBLED_MAX_M2, "%.2f m2" % area)
	_t.check("(e) the cut opens no slit between the junction's liners", slits.is_empty(), "%d grid points %s" % [slits.size(), str(slits)])
	holder.free()
