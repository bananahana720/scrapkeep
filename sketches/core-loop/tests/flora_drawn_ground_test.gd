extends SceneTree

# PLANT --plant-raw-ground -> [no plant more than 0.30m above drawn rock]
# Guards the offline seating tool (tools/park_flora_seat.gd) and Flora.foot_of:
# every flora stand seated where cliff_mask > 220 and a CliffSkin triangle exists
# underneath stores its drawn Y at stand[6], Flora.foot_of reads it without
# touching cliffs.res, and legacy 5-element rows still fall back to raw ground.

const Flora := preload("res://src/world/flora.gd")
const FloraSeat := preload("res://tools/park_flora_seat.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["park_dam", "park_flume", "park_pit"]
const MAX_GAP_M := 0.30
const EXPECTED_CHECKS := 4

var _t := T.new("flora_drawn_ground_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plant_raw := "--plant-raw-ground" in OS.get_cmdline_user_args()
	for map_id: String in PARKS:
		var flora_path := "res://assets/park/%s/flora.json" % map_id
		var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(flora_path))
		var use_stands: Array = stands if plant_raw else FloraSeat.seat_park(map_id, stands).stands
		var gfile := FileAccess.open_compressed("res://assets/park/%s/ground.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var heights: PackedFloat32Array = gfile.get_buffer(801 * 801 * 4).to_float32_array()
		gfile.close()
		var holes := FileAccess.get_file_as_bytes("res://assets/park/%s/holes.bin" % map_id)
		var raw_ground := Terrain.park_ground_callable(heights, holes, PackedFloat32Array())
		var mf := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var mask_buf := mf.get_buffer(801 * 801)
		mf.close()
		var need_cells := {}
		var masked_idx: Array[int] = []
		for i in use_stands.size():
			var st: Array = use_stands[i]
			var x := float(st[1])
			var z := float(st[2])
			var mx := clampi(roundi((x + 800.0) * 0.5), 0, 800)
			var mz := clampi(roundi((z + 800.0) * 0.5), 0, 800)
			if mask_buf[mz * 801 + mx] > 220:
				masked_idx.append(i)
				need_cells[Vector2i(int(floorf(x / 20.0)), int(floorf(z / 20.0)))] = true
		var pack := load("res://assets/park/%s/cliffs.res" % map_id) as Resource
		var tri_grid := FloraSeat.index_cliff_tiles(pack.get_meta(&"tiles"), pack.get_meta(&"places"), need_cells)
		var checked := 0
		var bad := 0
		var worst := 0.0
		var worst_at := ""
		for i in masked_idx:
			var st: Array = use_stands[i]
			var x := float(st[1])
			var z := float(st[2])
			var raw_y := (raw_ground.call(x, z, 0.0) as Vector3).y
			var cliff_y := FloraSeat.cliff_height_at(tri_grid, x, z, raw_y)
			if cliff_y <= -INF:
				continue
			checked += 1
			var placed_y := Flora.foot_of(st, raw_ground).y
			var gap := placed_y - cliff_y
			if gap > MAX_GAP_M:
				bad += 1
				if gap > worst:
					worst = gap
					worst_at = "%s(%.1f,%.1f)" % [st[0], x, z]
		print("flora_drawn_ground %s: masked=%d checked=%d bad=%d worst=%.2fm at %s plant_raw=%s" % [
			map_id, masked_idx.size(), checked, bad, worst, worst_at, plant_raw])
		_t.check("%s: no plant more than %.2fm above drawn rock" % [map_id, MAX_GAP_M],
				checked > 0 and bad == 0,
				"checked=%d bad=%d worst=%.2fm at %s" % [checked, bad, worst, worst_at])
	var legacy_cb := func(x: float, z: float, _l: float) -> Vector3: return Vector3(x, 42.5, z)
	_t.check("legacy 5-element row keeps raw ground height",
			is_equal_approx(Flora.foot_of(["sagebrush", 1.0, 2.0, 0.0, 1.0], legacy_cb).y, 42.5)
			and is_equal_approx(Flora.foot_of(["sagebrush", 1.0, 2.0, 0.0, 1.0, 0.0, 31.25], legacy_cb).y, 31.25),
			"foot_of mismatch")
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())
