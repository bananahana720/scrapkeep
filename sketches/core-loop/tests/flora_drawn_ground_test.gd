extends SceneTree

# PLANT --plant-raw-ground -> [no plant more than 0.30m above drawn rock]
# PLANT --plant-steep-seat -> [no seated plant on rock steeper than 40 deg]
# Guards the offline seating tool (tools/park_flora_seat.gd) and Flora.foot_of:
# every flora stand seated where cliff_mask > 220 and a CliffSkin triangle exists
# underneath stores its drawn Y at stand[6], stays within drop <= 1.5 m and
# slope <= 40 deg, Flora.foot_of reads it without touching cliffs.res, and
# legacy 5-element rows still fall back to raw ground.

const Flora := preload("res://src/world/flora.gd")
const FloraSeat := preload("res://tools/park_flora_seat.gd")
const Terrain := preload("res://src/world/terrain.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := ["park_dam", "park_flume", "park_pit"]
const MAX_GAP_M := 0.30
const EXPECTED_CHECKS := 7

var _t := T.new("flora_drawn_ground_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var plant_raw := "--plant-raw-ground" in args
	var plant_steep := "--plant-steep-seat" in args
	for map_id: String in PARKS:
		var flora_path := "res://assets/park/%s/flora.json" % map_id
		var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(flora_path))
		var use_stands: Array = stands if plant_raw else FloraSeat.seat_park(map_id, stands).stands
		var gfile := FileAccess.open_compressed("res://assets/park/%s/ground.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var heights: PackedFloat32Array = gfile.get_buffer(801 * 801 * 4).to_float32_array()
		gfile.close()
		var holes := FileAccess.get_file_as_bytes("res://assets/park/%s/holes.bin" % map_id)
		var under := PackedFloat32Array()
		var uf := FileAccess.open_compressed("res://assets/park/%s/under.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if uf != null:
			under = uf.get_buffer(800 * 800 * 4).to_float32_array()
			uf.close()
		var raw_ground := Terrain.park_ground_callable(heights, holes, under)
		var mf := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		var mask_buf := mf.get_buffer(801 * 801)
		mf.close()
		var need_cells := {}
		if plant_steep:
			for st: Array in stands:
				var sx := float(st[1])
				var sz := float(st[2])
				if mask_buf[clampi(roundi((sz + 800.0) * 0.5), 0, 800) * 801 + clampi(roundi((sx + 800.0) * 0.5), 0, 800)] > 220:
					need_cells[Vector2i(int(floorf(sx / 20.0)), int(floorf(sz / 20.0)))] = true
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
		if plant_steep:
			for st: Array in stands:
				var sx := float(st[1])
				var sz := float(st[2])
				if mask_buf[clampi(roundi((sz + 800.0) * 0.5), 0, 800) * 801 + clampi(roundi((sx + 800.0) * 0.5), 0, 800)] <= 220:
					continue
				var ry := (raw_ground.call(sx, sz, 0.0) as Vector3).y
				var surf := FloraSeat.cliff_surface_at(tri_grid, sx, sz, ry)
				if bool(surf.hit) and float(surf.ny) < FloraSeat.MIN_NY:
					var planted := [st[0], st[1], st[2], st[3], st[4], 0.0, snappedf(float(surf.y), 0.01)]
					use_stands.append(planted)
					masked_idx.append(use_stands.size() - 1)
					break
		var checked := 0
		var bad_gap := 0
		var bad_steep := 0
		var worst_gap := 0.0
		var worst_slope_deg := 0.0
		var worst_at := ""
		var worst_steep_at := ""
		for i in masked_idx:
			var st: Array = use_stands[i]
			var x := float(st[1])
			var z := float(st[2])
			var raw_y := (raw_ground.call(x, z, 0.0) as Vector3).y
			var surf := FloraSeat.cliff_surface_at(tri_grid, x, z, raw_y)
			if not bool(surf.hit):
				continue
			checked += 1
			var cliff_y := float(surf.y)
			var ny := float(surf.ny)
			var placed_y := Flora.foot_of(st, raw_ground).y
			var gap := placed_y - cliff_y
			if gap > MAX_GAP_M:
				bad_gap += 1
				if gap > worst_gap:
					worst_gap = gap
					worst_at = "%s(%.1f,%.1f)" % [st[0], x, z]
			var deg := rad_to_deg(acos(clampf(ny, -1.0, 1.0)))
			if deg > worst_slope_deg:
				worst_slope_deg = deg
			if ny < FloraSeat.MIN_NY:
				bad_steep += 1
				if worst_steep_at.is_empty():
					worst_steep_at = "%s(%.1f,%.1f,%.1fdeg)" % [st[0], x, z, deg]
		print("flora_drawn_ground %s: masked=%d checked=%d bad_gap=%d worst_gap=%.2fm at %s bad_steep=%d worst_slope=%.1fdeg at %s plant_raw=%s plant_steep=%s" % [
			map_id, masked_idx.size(), checked, bad_gap, worst_gap, worst_at, bad_steep, worst_slope_deg, worst_steep_at, plant_raw, plant_steep])
		_t.check("%s: no plant more than %.2fm above drawn rock" % [map_id, MAX_GAP_M],
				checked > 0 and bad_gap == 0,
				"checked=%d bad_gap=%d worst_gap=%.2fm at %s" % [checked, bad_gap, worst_gap, worst_at])
		_t.check("%s: no seated plant on rock steeper than 40 deg" % map_id,
				checked > 0 and bad_steep == 0,
				"checked=%d bad_steep=%d worst_slope=%.1fdeg at %s" % [checked, bad_steep, worst_slope_deg, worst_steep_at])
	var legacy_cb := func(x: float, z: float, _l: float) -> Vector3: return Vector3(x, 42.5, z)
	_t.check("legacy 5-element row keeps raw ground height",
			is_equal_approx(Flora.foot_of(["sagebrush", 1.0, 2.0, 0.0, 1.0], legacy_cb).y, 42.5)
			and is_equal_approx(Flora.foot_of(["sagebrush", 1.0, 2.0, 0.0, 1.0, 0.0, 31.25], legacy_cb).y, 31.25),
			"foot_of mismatch")
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())
