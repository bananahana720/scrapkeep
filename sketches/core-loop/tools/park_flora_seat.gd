extends SceneTree

# Offline tool (run by Build after a park cliff bake, never at game load):
# computes the drawn CliffSkin rock height for any flora stand sitting where
# cliff_mask discards Terrain3D, and stores it as stand[6] ([species, x, z,
# turn_deg, size, hang_m, drawn_y]). Rows without stand[6] keep legacy behavior.
#
#   godot --headless --path sketches/core-loop --script res://tools/park_flora_seat.gd -- --map=park_dam --out=res://artifacts/local/w1-floating-tree/park_dam_flora_seated.json

const Terrain := preload("res://src/world/terrain.gd")

const SIDE := 801
const HALF := 800.0
const MASK_CUTOFF := 220
const QUERY_CELL_M := 20.0
const SNAP_EPS_M := 0.01


func _initialize() -> void:
	var map_id := ""
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map_id = arg.trim_prefix("--map=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	if map_id.is_empty():
		printerr("park_flora_seat: pass --map=<park_id> [--out=<path>]")
		quit(1)
		return
	var src_path := "res://assets/park/%s/flora.json" % map_id
	if out_path.is_empty():
		out_path = src_path
	var started := Time.get_ticks_msec()
	var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(src_path))
	var res := seat_park(map_id, stands)
	if res.has("error"):
		printerr("park_flora_seat: %s failed: %s" % [map_id, res.error])
		quit(1)
		return
	var seated: Array = res.stands
	var lines: Array[String] = []
	for row: Array in seated:
		lines.append("  " + JSON.stringify(row))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("park_flora_seat: cannot write %s" % out_path)
		quit(1)
		return
	f.store_string("[\n" + ",\n".join(lines) + "\n]\n")
	f.close()
	print("park_flora_seat: %s wrote %s (%d stands, %d seated, worst_drop=%.2fm) in %d ms" % [
		map_id, out_path, seated.size(), int(res.seated_count), float(res.worst_drop), Time.get_ticks_msec() - started])
	quit(0)


static func seat_park(map_id: String, stands: Array) -> Dictionary:
	var dir := "res://assets/park/%s" % map_id
	var gfile := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if gfile == null:
		return {"error": "no ground.bin in %s" % dir}
	var heights: PackedFloat32Array = gfile.get_buffer(SIDE * SIDE * 4).to_float32_array()
	gfile.close()
	var holes := FileAccess.get_file_as_bytes(dir + "/holes.bin")
	var mfile := FileAccess.open_compressed(dir + "/cliff_mask.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if mfile == null:
		return {"error": "no cliff_mask.bin in %s" % dir}
	var mask_buf := mfile.get_buffer(SIDE * SIDE)
	mfile.close()
	var need_cells := {}
	for stand: Array in stands:
		var sx := float(stand[1])
		var sz := float(stand[2])
		if _mask_at(mask_buf, sx, sz) > MASK_CUTOFF:
			var cx := int(floorf(sx / QUERY_CELL_M))
			var cz := int(floorf(sz / QUERY_CELL_M))
			need_cells[Vector2i(cx, cz)] = true
	var tri_grid := {}
	if not need_cells.is_empty():
		var pack := load(dir + "/cliffs.res") as Resource
		if pack == null or not pack.has_meta(&"tiles"):
			return {"error": "no cliffs.res in %s" % dir}
		tri_grid = index_cliff_tiles(pack.get_meta(&"tiles"), pack.get_meta(&"places"), need_cells)
	var out: Array = []
	var seated_count := 0
	var worst_drop := 0.0
	for stand: Array in stands:
		var row := stand.duplicate()
		var sx := float(row[1])
		var sz := float(row[2])
		var raw_y := Terrain.grid_height(heights, sx, sz, holes)
		if _mask_at(mask_buf, sx, sz) > MASK_CUTOFF:
			var cliff_y := cliff_height_at(tri_grid, sx, sz, raw_y)
			if cliff_y > -INF and absf(cliff_y - raw_y) > SNAP_EPS_M:
				var hang := float(row[5]) if row.size() > 5 else 0.0
				var drawn_y := snappedf(cliff_y, 0.01)
				if row.size() > 6:
					row[6] = drawn_y
				else:
					row = [row[0], row[1], row[2], row[3], row[4], hang, drawn_y]
				seated_count += 1
				worst_drop = maxf(worst_drop, raw_y - drawn_y)
		out.append(row)
	return {"stands": out, "seated_count": seated_count, "worst_drop": worst_drop}


static func _mask_at(mask_buf: PackedByteArray, x: float, z: float) -> int:
	var mx := clampi(roundi((x + HALF) * 0.5), 0, SIDE - 1)
	var mz := clampi(roundi((z + HALF) * 0.5), 0, SIDE - 1)
	return mask_buf[mz * SIDE + mx]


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
				for cx in range(int(floorf(minf(a.x, minf(b.x, c.x)) / QUERY_CELL_M)), int(floorf(maxf(a.x, maxf(b.x, c.x)) / QUERY_CELL_M)) + 1):
					for cz in range(int(floorf(minf(a.z, minf(b.z, c.z)) / QUERY_CELL_M)), int(floorf(maxf(a.z, maxf(b.z, c.z)) / QUERY_CELL_M)) + 1):
						var key := Vector2i(cx, cz)
						if not need_cells.has(key):
							continue
						if not tri_grid.has(key):
							tri_grid[key] = []
						tri_grid[key].append([a, b, c])
	return tri_grid


static func cliff_height_at(tri_grid: Dictionary, x: float, z: float, ref_y: float) -> float:
	var key := Vector2i(int(floorf(x / QUERY_CELL_M)), int(floorf(z / QUERY_CELL_M)))
	if not tri_grid.has(key):
		return -INF
	var best := -INF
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
			if py <= ref_y + 2.0 and py > best:
				best = py
	return best
