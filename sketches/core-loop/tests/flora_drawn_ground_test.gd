extends SceneTree

# PLANT --plant-raw-ground -> [no plant more than 0.30m above drawn rock]
# Guards CliffSkin.drawn_ground across parks whose cliff_mask discards Terrain3D:
# every flora stand seated where cliff_mask > 220 and a CliffSkin triangle exists
# underneath must sit at most 0.30 m above that drawn rock surface.

const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["park_dam", "park_flume", "park_pit"]
const MAX_GAP_M := 0.30
const EXPECTED_CHECKS := 3

var _t := T.new("flora_drawn_ground_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plant_raw := "--plant-raw-ground" in OS.get_cmdline_user_args()
	for map_id: String in PARKS:
		var flora_path := "res://assets/park/%s/flora.json" % map_id
		var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(flora_path))
		var gfile := FileAccess.open_compressed("res://assets/park/%s/ground.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var heights: PackedFloat32Array = gfile.get_buffer(801 * 801 * 4).to_float32_array()
		gfile.close()
		var holes := FileAccess.get_file_as_bytes("res://assets/park/%s/holes.bin" % map_id)
		var raw_ground := Terrain.park_ground_callable(heights, holes, PackedFloat32Array())
		var use_ground := raw_ground if plant_raw else CliffSkin.drawn_ground(map_id, raw_ground, stands)
		var mf := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var mask_buf := mf.get_buffer(801 * 801)
		mf.close()
		var need_cells := {}
		var masked := []
		for st: Array in stands:
			var x := float(st[1])
			var z := float(st[2])
			var mx := clampi(roundi((x + 800.0) * 0.5), 0, 800)
			var mz := clampi(roundi((z + 800.0) * 0.5), 0, 800)
			if mask_buf[mz * 801 + mx] > 220:
				masked.append([st[0], x, z])
				need_cells[Vector2i(int(floorf(x / 20.0)), int(floorf(z / 20.0)))] = true
		var pack := load("res://assets/park/%s/cliffs.res" % map_id) as Resource
		var meshes: Array = pack.get_meta(&"tiles")
		var places: PackedVector3Array = pack.get_meta(&"places")
		var tri_grid := _build_grid(meshes, places, need_cells)
		var checked := 0
		var bad := 0
		var worst := 0.0
		var worst_at := ""
		for m in masked:
			var x: float = m[1]
			var z: float = m[2]
			var raw_y := (raw_ground.call(x, z, 0.0) as Vector3).y
			var cliff_y := _cliff_y(tri_grid, x, z, raw_y)
			if cliff_y <= -INF:
				continue
			checked += 1
			var placed_y := (use_ground.call(x, z, 0.0) as Vector3).y
			var gap := placed_y - cliff_y
			if gap > MAX_GAP_M:
				bad += 1
				if gap > worst:
					worst = gap
					worst_at = "%s(%.1f,%.1f)" % [m[0], x, z]
		print("flora_drawn_ground %s: masked=%d checked=%d bad=%d worst=%.2fm at %s plant_raw=%s" % [
			map_id, masked.size(), checked, bad, worst, worst_at, plant_raw])
		_t.check("%s: no plant more than %.2fm above drawn rock" % [map_id, MAX_GAP_M],
				checked > 0 and bad == 0,
				"checked=%d bad=%d worst=%.2fm at %s" % [checked, bad, worst, worst_at])
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


static func _build_grid(meshes: Array, places: PackedVector3Array, need_cells: Dictionary) -> Dictionary:
	var grid := {}
	for i in meshes.size():
		var mesh := meshes[i] as ArrayMesh
		if mesh == null:
			continue
		var off := places[i]
		var box := mesh.get_aabb()
		box.position += off
		var hit := false
		for cx in range(int(floorf(box.position.x / 20.0)), int(floorf(box.end.x / 20.0)) + 1):
			for cz in range(int(floorf(box.position.z / 20.0)), int(floorf(box.end.z / 20.0)) + 1):
				if need_cells.has(Vector2i(cx, cz)):
					hit = true
					break
			if hit:
				break
		if not hit:
			continue
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var ntris := idx.size() / 3 if idx.size() > 0 else pts.size() / 3
			for t in ntris:
				var a := pts[idx[t * 3]] + off
				var b := pts[idx[t * 3 + 1]] + off
				var c := pts[idx[t * 3 + 2]] + off
				for cx in range(int(floorf(minf(a.x, minf(b.x, c.x)) / 20.0)), int(floorf(maxf(a.x, maxf(b.x, c.x)) / 20.0)) + 1):
					for cz in range(int(floorf(minf(a.z, minf(b.z, c.z)) / 20.0)), int(floorf(maxf(a.z, maxf(b.z, c.z)) / 20.0)) + 1):
						var k := Vector2i(cx, cz)
						if not need_cells.has(k):
							continue
						if not grid.has(k):
							grid[k] = []
						grid[k].append([a, b, c])
	return grid


static func _cliff_y(grid: Dictionary, x: float, z: float, ref_y: float) -> float:
	var k := Vector2i(int(floorf(x / 20.0)), int(floorf(z / 20.0)))
	if not grid.has(k):
		return -INF
	var best := -INF
	for tri: Array in grid[k]:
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
