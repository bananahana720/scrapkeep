extends SceneTree

# Offline tool (run by Build after a park cliff bake, never at game load):
# seats, moves, or removes flora stands where cliff_mask discards Terrain3D.
#   - Masked with a cliff triangle passing drop <= 1.5 m and slope <= 40 deg:
#     seated on the drawn rock (stand[6] = snappedf(cliff_y, 0.01)).
#   - Masked with a cliff triangle failing either drop or slope:
#     moved to the nearest valid unmasked spot within 12 m (fixed search order)
#     that has ground slope <= 40 deg, is outside clear lanes (FloraClear bands,
#     spawn sight lane, buildings, and ParkGraph.LINE cells), and is >= 2 m from
#     any other plant of its size tier. Only plants with no valid spot within
#     12 m are removed.
#   - Masked with no cliff triangle underneath (sky-deck rows) stay untouched.
#
#   godot --headless --path sketches/core-loop --script res://tools/park_flora_seat.gd -- --map=park_dam
#   godot --headless --path sketches/core-loop --script res://tools/park_flora_seat.gd -- --all --dry-run

const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Rows := preload("res://src/world/flora_rows.gd")
const FloraClear := preload("res://tools/flora_clear.gd")

const BAKE_SCHEMA := "scrapkeep-flora-seat/1"
const PARK_DIR := "res://src/world/park"
const OUT_DIR := "res://assets/park"
const TOOL_FILES := [
	"res://tools/park_flora_seat.gd",
	"res://tools/flora_clear.gd",
	"res://src/world/flora_rows.gd",
	"res://src/world/terrain.gd",
	"res://src/world/park/ground_squares.gd",
	"res://src/world/park/park_graph.gd",
	"res://src/world/park/park_map.gd",
]

const ALL_PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_crown", "park_islands"]
const SIDE := 801
const CELLS := 800
const HALF := 800.0
const MASK_CUTOFF := 220
const QUERY_CELL_M := 20.0
const SNAP_EPS_M := 0.01

const MAX_DROP_M := 1.5
const MAX_SLOPE_DEG := 40.0
const MIN_NY := 0.766044443118978 # cos(deg_to_rad(40.0))
const MOVE_RADIUS_M := 12.0
const MOVE_STEP_M := 0.5
const MIN_SAME_SIZE_GAP_M := 2.0
const LINE_CELL_HALF_M := 4.0 # ParkGraph.STEP_M * 0.5
const OCC_CELL_M := 2.0
const TROUGH_CELL_M := 24.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var map_id := ""
	var out_path := ""
	var do_all := false
	var dry_run := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_id = arg.trim_prefix("--map=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
		elif arg == "--all":
			do_all = true
		elif arg == "--dry-run":
			dry_run = true
	if not do_all and map_id.is_empty():
		printerr("park_flora_seat: pass --map=<park_id> [--out=<path>] [--dry-run] or --all --dry-run")
		quit(1)
		return
	var targets: Array[String] = []
	if do_all:
		for p: String in ALL_PARKS:
			targets.append(p)
	else:
		targets.append(map_id)
	for target: String in targets:
		var src_path := "res://assets/park/%s/flora.json" % target
		var dst_path := out_path if (not do_all and not out_path.is_empty()) else src_path
		var started := Time.get_ticks_msec()
		var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(src_path))
		var res := seat_park(target, stands)
		if res.has("error"):
			printerr("park_flora_seat: %s failed: %s" % [target, res.error])
			quit(1)
			return
		if not dry_run:
			var lines: Array[String] = []
			for row: Array in res.stands:
				lines.append("  " + JSON.stringify(row))
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst_path.get_base_dir()))
			var f := FileAccess.open(dst_path, FileAccess.WRITE)
			if f == null:
				printerr("park_flora_seat: cannot write %s" % dst_path)
				quit(1)
				return
			f.store_string("[\n" + ",\n".join(lines) + "\n]\n")
			f.close()
			if dst_path == src_path:
				_write_meta(target, res)
		var pct := 100.0 * float(res.removed_count) / maxf(1.0, float(stands.size()))
		print("park_flora_seat: %s total=%d out=%d seated=%d moved=%d removed=%d (%.2f%%) no_cliff_hit=%d fail(drop=%d,steep=%d,both=%d) worst_drop=%.2fm worst_slope=%.1fdeg ms=%d%s" % [
			target, stands.size(), res.stands.size(), int(res.seated_count), int(res.moved_count),
			int(res.removed_count), pct, int(res.no_cliff_hit_count),
			int(res.drop_only), int(res.steep_only), int(res.both_fail),
			float(res.worst_drop), float(res.worst_slope_deg),
			Time.get_ticks_msec() - started,
			" [dry-run]" if dry_run else " -> " + dst_path])
		if not res.removed_list.is_empty():
			var emptiest: Dictionary = _emptiest_spot(res.removed_list, res.stands)
			print("  emptiest_removed %s: at=(%.1f, %.1f) species=%s reason=%s nearest_survivor=%.1fm removed_within_25m=%d" % [
				target, float(emptiest.x), float(emptiest.z), String(emptiest.species),
				String(emptiest.reason), float(emptiest.nearest_m), int(emptiest.local_removed)])
	quit(0)


static func _search_offsets() -> Array[Vector2]:
	var entries: Array = []
	var steps := int(roundf(MOVE_RADIUS_M / MOVE_STEP_M))
	var max_sq := steps * steps
	for iz in range(-steps, steps + 1):
		for ix in range(-steps, steps + 1):
			var dsq := ix * ix + iz * iz
			if dsq == 0 or dsq > max_sq:
				continue
			entries.append([dsq, iz, ix])
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		if a[1] != b[1]:
			return a[1] < b[1]
		return a[2] < b[2]
	)
	var out: Array[Vector2] = []
	out.resize(entries.size())
	for i in entries.size():
		var e: Array = entries[i]
		out[i] = Vector2(float(e[2]) * MOVE_STEP_M, float(e[1]) * MOVE_STEP_M)
	return out


static func _size_tier(base_spread_m: float) -> int:
	if base_spread_m >= 1.5:
		return 2
	if base_spread_m >= 0.55:
		return 1
	return 0


static func seat_park(map_id: String, stands: Array) -> Dictionary:
	var dir := "res://assets/park/%s" % map_id
	var gfile := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if gfile == null:
		return {"error": "no ground.bin in %s" % dir}
	var heights: PackedFloat32Array = gfile.get_buffer(SIDE * SIDE * 4).to_float32_array()
	gfile.close()
	var holes: PackedByteArray = GroundSquares.read(dir)
	var under := PackedFloat32Array()
	var ufile := FileAccess.open_compressed(dir + "/under.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if ufile != null:
		under = ufile.get_buffer(CELLS * CELLS * 4).to_float32_array()
		ufile.close()
	var mfile := FileAccess.open_compressed(dir + "/cliff_mask.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if mfile == null:
		return {"error": "no cliff_mask.bin in %s" % dir}
	var mask_buf := mfile.get_buffer(SIDE * SIDE)
	mfile.close()

	var raw_ground := Terrain.park_ground_callable(heights, holes, under)
	var layout := {}
	var layout_path := FloraClear.LAYOUT % map_id
	if FileAccess.file_exists(layout_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(layout_path))
		if parsed is Dictionary:
			layout = parsed
	var trough_grid := {}
	var spawn := Vector2.ZERO
	var ahead := Vector2.ZERO
	var has_spawn := false
	var buildings: Array = []
	if not layout.is_empty():
		var bands := FloraClear.bands(layout, raw_ground)
		for band: Array in bands:
			var bp: Vector2 = band[0]
			var br := float(band[1])
			var c0x := int(floorf((bp.x - br - 8.0) / TROUGH_CELL_M))
			var c1x := int(floorf((bp.x + br + 8.0) / TROUGH_CELL_M))
			var c0z := int(floorf((bp.y - br - 8.0) / TROUGH_CELL_M))
			var c1z := int(floorf((bp.y + br + 8.0) / TROUGH_CELL_M))
			for cx in range(c0x, c1x + 1):
				for cz in range(c0z, c1z + 1):
					var tk := Vector2i(cx, cz)
					if not trough_grid.has(tk):
						trough_grid[tk] = []
					trough_grid[tk].append(band)
		if layout.has("spawn"):
			spawn = Vector2(float(layout.spawn.at[0]), float(layout.spawn.at[1]))
			var facing := ParkMap.facing(float(layout.spawn.heading_deg))
			ahead = spawn + Vector2(facing.x, facing.z) * FloraClear.AHEAD_M
			has_spawn = true
		var bnames: Array = FloraClear.BUILDINGS.get(map_id, [])
		if not bnames.is_empty() and layout.has("park_rows"):
			for prow: Dictionary in layout.park_rows:
				if prow.id in bnames:
					buildings.append(prow)

	var line_grid := {}
	var graph_path := dir + "/graph.bin"
	if FileAccess.file_exists(graph_path):
		var graph = ParkGraph.read(graph_path)
		if graph != null:
			for n in graph.node_flags.size():
				if graph.node_flags[n] & ParkGraph.LINE != 0:
					var gx := float(graph.px[n])
					var gz := float(graph.pz[n])
					var lk := Vector2i(int(floorf(gx / ParkGraph.STEP_M)), int(floorf(gz / ParkGraph.STEP_M)))
					if not line_grid.has(lk):
						line_grid[lk] = []
					line_grid[lk].append(Vector2(gx, gz))

	var need_cells := {}
	for stand: Array in stands:
		var sx := float(stand[1])
		var sz := float(stand[2])
		if _mask_at(mask_buf, sx, sz) > MASK_CUTOFF:
			need_cells[Vector2i(int(floorf(sx / QUERY_CELL_M)), int(floorf(sz / QUERY_CELL_M)))] = true
	var tri_grid := {}
	if not need_cells.is_empty():
		var pack := load(dir + "/cliffs.res") as Resource
		if pack == null or not pack.has_meta(&"tiles"):
			return {"error": "no cliffs.res in %s" % dir}
		tri_grid = index_cliff_tiles(pack.get_meta(&"tiles"), pack.get_meta(&"places"), need_cells)

	var spread_cache := {}
	var slots: Array = []
	slots.resize(stands.size())
	var occ := [{}, {}, {}]
	var to_move: Array[int] = []
	var reasons := {}
	var seated_count := 0
	var no_cliff_hit_count := 0
	var drop_only := 0
	var steep_only := 0
	var both_fail := 0
	var worst_drop := 0.0
	var worst_slope_deg := 0.0

	for i in stands.size():
		var row: Array = stands[i].duplicate()
		var species := String(row[0])
		var sx := float(row[1])
		var sz := float(row[2])
		var tier := _size_tier(_spread(species, spread_cache))
		if _mask_at(mask_buf, sx, sz) <= MASK_CUTOFF:
			slots[i] = row
			_occ_add(occ[tier], sx, sz)
			continue
		var raw_y := Terrain.grid_height(heights, sx, sz, holes, under)
		var surf := cliff_surface_at(tri_grid, sx, sz, raw_y)
		if not bool(surf.hit):
			slots[i] = row
			_occ_add(occ[tier], sx, sz)
			no_cliff_hit_count += 1
			continue
		var cliff_y := float(surf.y)
		var ny := float(surf.ny)
		var drop := raw_y - cliff_y
		var fail_drop := drop > MAX_DROP_M
		var fail_steep := ny < MIN_NY
		if not fail_drop and not fail_steep:
			if absf(cliff_y - raw_y) > SNAP_EPS_M:
				var hang := float(row[5]) if row.size() > 5 else 0.0
				var drawn_y := snappedf(cliff_y, 0.01)
				if row.size() > 6:
					row[6] = drawn_y
				else:
					row = [row[0], row[1], row[2], row[3], row[4], hang, drawn_y]
			elif row.size() > 6: # The drawn rock is the ground here now: a height from an older bake would hang it in the air.
				row[6] = snappedf(cliff_y, 0.01)
			slots[i] = row
			_occ_add(occ[tier], sx, sz)
			seated_count += 1
			worst_drop = maxf(worst_drop, drop)
			worst_slope_deg = maxf(worst_slope_deg, rad_to_deg(acos(clampf(ny, -1.0, 1.0))))
		else:
			if fail_drop and fail_steep:
				both_fail += 1
				reasons[i] = "both(drop=%.2f,deg=%.1f)" % [drop, rad_to_deg(acos(clampf(ny, -1.0, 1.0)))]
			elif fail_drop:
				drop_only += 1
				reasons[i] = "drop(%.2f)" % drop
			else:
				steep_only += 1
				reasons[i] = "steep(%.1f)" % rad_to_deg(acos(clampf(ny, -1.0, 1.0)))
			to_move.append(i)

	var offsets := _search_offsets()
	var moved_count := 0
	var removed_count := 0
	var removed_list: Array = []

	for i: int in to_move:
		var row: Array = stands[i].duplicate()
		var species := String(row[0])
		var sx := float(row[1])
		var sz := float(row[2])
		var sz_scale := float(row[4])
		var base_spread := _spread(species, spread_cache)
		var reach := base_spread * sz_scale
		var tier := _size_tier(base_spread)
		var is_low := bool(Rows.SPECIES.get(species, {}).get("low", false))
		var placed := false
		for off: Vector2 in offsets:
			var nx := sx + off.x
			var nz := sz + off.y
			if nx < -HALF + 1.0 or nx > HALF - 1.0 or nz < -HALF + 1.0 or nz > HALF - 1.0:
				continue
			if _is_hole(holes, nx, nz):
				continue
			if _mask_at(mask_buf, nx, nz) > MASK_CUTOFF:
				continue
			if _ground_ny(heights, holes, under, nx, nz) < MIN_NY:
				continue
			if _too_close(occ[tier], nx, nz, MIN_SAME_SIZE_GAP_M):
				continue
			if _in_clear_lane(trough_grid, line_grid, spawn, ahead, has_spawn, buildings, is_low, reach, nx, nz):
				continue
			var mx := snappedf(nx, 0.01)
			var mz := snappedf(nz, 0.01)
			var hang := float(row[5]) if row.size() > 5 else 0.0
			if absf(hang) > 0.0:
				slots[i] = [row[0], mx, mz, row[3], row[4], hang]
			else:
				slots[i] = [row[0], mx, mz, row[3], row[4]]
			_occ_add(occ[tier], mx, mz)
			moved_count += 1
			placed = true
			break
		if not placed:
			slots[i] = null
			removed_count += 1
			removed_list.append({"x": sx, "z": sz, "species": species, "reason": reasons.get(i, "")})

	var out: Array = []
	for item in slots:
		if item != null:
			out.append(item)
	return {
		"stands": out,
		"seated_count": seated_count,
		"moved_count": moved_count,
		"removed_count": removed_count,
		"no_cliff_hit_count": no_cliff_hit_count,
		"drop_only": drop_only,
		"steep_only": steep_only,
		"both_fail": both_fail,
		"worst_drop": worst_drop,
		"worst_slope_deg": worst_slope_deg,
		"removed_list": removed_list,
	}


static func _occ_add(grid: Dictionary, x: float, z: float) -> void:
	var k := Vector2i(int(floorf(x / OCC_CELL_M)), int(floorf(z / OCC_CELL_M)))
	if not grid.has(k):
		grid[k] = []
	grid[k].append(Vector2(x, z))


static func _too_close(grid: Dictionary, x: float, z: float, min_dist: float) -> bool:
	var dsq := min_dist * min_dist
	var cx := int(floorf(x / OCC_CELL_M))
	var cz := int(floorf(z / OCC_CELL_M))
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			var k := Vector2i(cx + ox, cz + oz)
			if not grid.has(k):
				continue
			for p: Vector2 in grid[k]:
				var dx := p.x - x
				var dz := p.y - z
				if dx * dx + dz * dz < dsq:
					return true
	return false


static func tool_sha256() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for file: String in TOOL_FILES:
		ctx.update(FileAccess.get_file_as_bytes(file))
	return ctx.finish().hex_encode()


static func _write_meta(map_id: String, res: Dictionary) -> void:
	var dir := "%s/%s" % [OUT_DIR, map_id]
	var info := {
		"schema": BAKE_SCHEMA,
		"map": map_id,
		"park_sha256": FileAccess.get_sha256("%s/%s.json" % [PARK_DIR, map_id]),
		"cliffs_json_sha256": FileAccess.get_sha256(dir + "/cliffs.json"),
		"tool_sha256": tool_sha256(),
		"files": {"flora.json": FileAccess.get_sha256(dir + "/flora.json")},
		"stands": res.stands.size(),
		"seated": int(res.seated_count),
		"no_cliff_hit": int(res.no_cliff_hit_count),
	}
	var f := FileAccess.open(dir + "/flora_seat.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(info, "  ") + "\n")
		f.close()


static func _in_clear_lane(trough_grid: Dictionary, line_grid: Dictionary, spawn: Vector2, ahead: Vector2, has_spawn: bool, buildings: Array, is_low: bool, reach: float, x: float, z: float) -> bool:
	var at := Vector2(x, z)
	if has_spawn and at.distance_to(Geometry2D.get_closest_point_to_segment(at, spawn, ahead)) < FloraClear.AHEAD_HALF_M + reach:
		return true
	if not line_grid.is_empty():
		var lcx := int(floorf(x / ParkGraph.STEP_M))
		var lcz := int(floorf(z / ParkGraph.STEP_M))
		var llim := LINE_CELL_HALF_M + reach
		var lsq := llim * llim
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				var lk := Vector2i(lcx + ox, lcz + oz)
				if not line_grid.has(lk):
					continue
				for lp: Vector2 in line_grid[lk]:
					var dx := lp.x - x
					var dz := lp.y - z
					if dx * dx + dz * dz < lsq:
						return true
	if not is_low:
		for prow: Dictionary in buildings:
			if ParkMap.footprint_contains(prow, at, FloraClear.BESIDE_M + reach):
				return true
		if not trough_grid.is_empty():
			var tk := Vector2i(int(floorf(x / TROUGH_CELL_M)), int(floorf(z / TROUGH_CELL_M)))
			if trough_grid.has(tk):
				for band: Array in trough_grid[tk]:
					if at.distance_to(band[0]) < float(band[1]) + reach:
						return true
	return false


static func _spread(species: String, known: Dictionary) -> float:
	return float(FloraClear.spread(species, known))


static func _is_hole(holes: PackedByteArray, x: float, z: float) -> bool:
	if holes.is_empty():
		return false
	var gx := clampi(int((x + HALF) * 0.5), 0, CELLS - 1)
	var gz := clampi(int((z + HALF) * 0.5), 0, CELLS - 1)
	return holes[gz * CELLS + gx] == 1


static func _ground_ny(heights: PackedFloat32Array, holes: PackedByteArray, under: PackedFloat32Array, x: float, z: float) -> float:
	var h_w := Terrain.grid_height(heights, x - 1.0, z, holes, under, true)
	var h_e := Terrain.grid_height(heights, x + 1.0, z, holes, under, true)
	var h_n := Terrain.grid_height(heights, x, z - 1.0, holes, under, true)
	var h_s := Terrain.grid_height(heights, x, z + 1.0, holes, under, true)
	return Vector3(-(h_e - h_w) * 0.5, 1.0, -(h_s - h_n) * 0.5).normalized().y


static func _mask_at(mask_buf: PackedByteArray, x: float, z: float) -> int:
	var mx := clampi(roundi((x + HALF) * 0.5), 0, SIDE - 1)
	var mz := clampi(roundi((z + HALF) * 0.5), 0, SIDE - 1)
	return mask_buf[mz * SIDE + mx]


static func _emptiest_spot(removed_list: Array, survivors: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1.0
	for r: Dictionary in removed_list:
		var rx := float(r.x)
		var rz := float(r.z)
		var nearest_sq := INF
		for s: Array in survivors:
			var dx := float(s[1]) - rx
			var dz := float(s[2]) - rz
			var dsq := dx * dx + dz * dz
			if dsq < nearest_sq:
				nearest_sq = dsq
		var local_rem := 0
		for o: Dictionary in removed_list:
			var dx := float(o.x) - rx
			var dz := float(o.z) - rz
			if dx * dx + dz * dz <= 625.0:
				local_rem += 1
		var nearest_m := sqrt(nearest_sq) if nearest_sq < INF else 999.0
		var score := nearest_m + float(local_rem) * 1.5
		if score > best_score:
			best_score = score
			best = {"x": rx, "z": rz, "species": r.species, "reason": r.reason, "nearest_m": nearest_m, "local_removed": local_rem}
	return best


static func index_cliff_tiles(meshes: Array, places: PackedVector3Array, need_cells: Dictionary) -> Dictionary:
	var tri_grid := {}
	for i in meshes.size():
		var mesh := meshes[i] as ArrayMesh
		if mesh == null:
			continue
		var off := places[i]
		var box := mesh.get_aabb()
		box.position += off
		var bx0 := int(floorf(box.position.x / QUERY_CELL_M))
		var bx1 := int(floorf(box.end.x / QUERY_CELL_M))
		var bz0 := int(floorf(box.position.z / QUERY_CELL_M))
		var bz1 := int(floorf(box.end.z / QUERY_CELL_M))
		var overlaps := false
		for cx in range(bx0, bx1 + 1):
			for cz in range(bz0, bz1 + 1):
				if need_cells.has(Vector2i(cx, cz)):
					overlaps = true
					break
			if overlaps:
				break
		if not overlaps:
			continue
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var ntris := idx.size() / 3 if idx.size() > 0 else pts.size() / 3
			for t in ntris:
				var i0 := idx[t * 3] if idx.size() > 0 else t * 3
				var i1 := idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
				var i2 := idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
				var a := pts[i0] + off
				var b := pts[i1] + off
				var c := pts[i2] + off
				var ny := absf(((b - a).cross(c - a)).normalized().y)
				for cx in range(int(floorf(minf(a.x, minf(b.x, c.x)) / QUERY_CELL_M)), int(floorf(maxf(a.x, maxf(b.x, c.x)) / QUERY_CELL_M)) + 1):
					for cz in range(int(floorf(minf(a.z, minf(b.z, c.z)) / QUERY_CELL_M)), int(floorf(maxf(a.z, maxf(b.z, c.z)) / QUERY_CELL_M)) + 1):
						var key := Vector2i(cx, cz)
						if not need_cells.has(key):
							continue
						if not tri_grid.has(key):
							tri_grid[key] = []
						tri_grid[key].append([a, b, c, ny])
	return tri_grid


static func cliff_surface_at(tri_grid: Dictionary, x: float, z: float, ref_y: float) -> Dictionary:
	var key := Vector2i(int(floorf(x / QUERY_CELL_M)), int(floorf(z / QUERY_CELL_M)))
	if not tri_grid.has(key):
		return {"hit": false, "y": -INF, "ny": 0.0}
	var best_y := -INF
	var best_ny := 0.0
	for tri: Array in tri_grid[key]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var denom := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(denom) < 0.0001:
			continue
		var w0 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / denom
		var w1 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / denom
		var w2 := 1.0 - w0 - w1
		if w0 >= -0.001 and w1 >= -0.001 and w2 >= -0.001:
			var py := w0 * a.y + w1 * b.y + w2 * c.y
			if py <= ref_y + 2.0 and py > best_y:
				best_y = py
				best_ny = float(tri[3])
	return {"hit": best_y > -INF, "y": best_y, "ny": best_ny}


static func cliff_height_at(tri_grid: Dictionary, x: float, z: float, ref_y: float) -> float:
	return float(cliff_surface_at(tri_grid, x, z, ref_y).y)
