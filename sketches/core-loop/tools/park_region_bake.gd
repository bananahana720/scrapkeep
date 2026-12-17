extends SceneTree

# Offline Terrain3D region baker (second-stage bake, beside tools/park_graph.gd).
# Reads a park's JSON and park_bake.gd outputs (ground.bin, apron.bin, holes.bin,
# under.bin, surface.bin) and pre-bakes the four 1024x1024 Terrain3DRegion maps
# (height, control, mipmapped color) into assets/park/<map_id>/:
#
#   region_h_<0..3>.bin    1024x1024 FORMAT_RF height map, zstd
#   region_c_<0..3>.bin    1024x1024 FORMAT_RF control map, zstd (omitted when uniform AUTO_BIT)
#   region_col_<0..3>.bin  1024x1024 FORMAT_RGBA8 color map with full mip chain, zstd
#   terrain3d_bake.json    schema, map, input hashes, bite_masked, height ranges, file hashes
#
#   godot --headless --path sketches/core-loop --script res://tools/park_region_bake.gd -- --map=park_dam
#   godot --headless --path sketches/core-loop --script res://tools/park_region_bake.gd -- --all

const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

const BAKE_SCHEMA := "scrapkeep-terrain3d-bake/1"
const PARK_DIR := "res://src/world/park"
const OUT_DIR := "res://assets/park"
const ALL_MAPS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown", "park_test"]
const TOOL_FILES := [
	"res://tools/park_region_bake.gd",
	"res://src/core/park_defs.gd",
	"res://src/world/pylon_bite.gd",
]


func _initialize() -> void:
	var targets: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg == "--all":
			for id in ALL_MAPS:
				targets.append(id)
		elif arg.begins_with("--map="):
			targets.append(arg.trim_prefix("--map="))
	if targets.is_empty():
		printerr("park_region_bake: pass --map=<map_id> or --all")
		quit(2)
		return
	for map_id in targets:
		var t0 := Time.get_ticks_usec()
		var res := bake(map_id)
		if not res["ok"]:
			printerr("park_region_bake: %s failed: %s" % [map_id, "\n".join(res["errors"])])
			quit(1)
			return
		var info: Dictionary = res["info"]
		var bytes := 0
		for fname: String in (info["files"] as Dictionary).keys():
			bytes += FileAccess.get_file_as_bytes("%s/%s/%s" % [OUT_DIR, map_id, fname]).size()
		print("park_region_bake: %s -> %.2f MB in %.0f ms (bite_masked=%d)" % [
			map_id, bytes / 1048576.0, (Time.get_ticks_usec() - t0) / 1000.0, int(info["bite_masked"])])
	quit(0)


static func bake(map_id: String, out_dir := "") -> Dictionary:
	var park_path := "%s/%s.json" % [PARK_DIR, map_id]
	if out_dir.is_empty():
		out_dir = "%s/%s" % [OUT_DIR, map_id]
	if not FileAccess.file_exists(park_path):
		return {"ok": false, "errors": ["missing park file " + park_path], "info": {}}
	var bake_json := out_dir + "/bake.json"
	if not FileAccess.file_exists(bake_json):
		return {"ok": false, "errors": ["missing bake.json in " + out_dir], "info": {}}
	var map := ParkMap.new(park_path)
	if not map.ok:
		return {"ok": false, "errors": ["park schema failed: " + str(map.errors)], "info": {}}

	var built_pack: Dictionary = ParkTerrain.build_region_maps(map_id, map)
	var built_regions: Array = built_pack["regions"]
	var bite_masked: int = int(built_pack["bite_masked"])

	DirAccess.make_dir_recursive_absolute(out_dir)
	var errors: Array = []
	var files := {}
	var regions_meta: Array = []
	var color_bytes := 0
	for r in ParkTerrain.REGION_COUNT:
		var loc: Vector2i = ParkTerrain.REGIONS[r]
		var built: Array = built_regions[r]
		var h_img: Image = built[1]
		var c_img: Image = built[2]
		var col_img: Image = built[3]
		var h_range: Vector2 = built[4]
		var h_name := "region_h_%d.bin" % r
		var c_name := "region_c_%d.bin" % r
		var col_name := "region_col_%d.bin" % r
		var h_data := h_img.get_data()
		var c_data := c_img.get_data()
		var col_data := col_img.get_data()
		color_bytes = col_data.size()
		errors.append_array(_write_zstd(out_dir + "/" + h_name, h_data))
		var uniform_auto := _is_uniform_auto(c_data)
		if uniform_auto:
			if FileAccess.file_exists(out_dir + "/" + c_name):
				DirAccess.remove_absolute(out_dir + "/" + c_name)
			c_name = ""
		else:
			errors.append_array(_write_zstd(out_dir + "/" + c_name, c_data))
		errors.append_array(_write_zstd(out_dir + "/" + col_name, col_data))
		if not errors.is_empty():
			return {"ok": false, "errors": errors, "info": {}}
		files[h_name] = FileAccess.get_sha256(out_dir + "/" + h_name)
		if not c_name.is_empty():
			files[c_name] = FileAccess.get_sha256(out_dir + "/" + c_name)
		files[col_name] = FileAccess.get_sha256(out_dir + "/" + col_name)
		regions_meta.append({
			"location": [loc.x, loc.y],
			"height_range": [h_range.x, h_range.y],
			"height": h_name,
			"control": c_name,
			"color": col_name,
		})

	var info := {
		"schema": BAKE_SCHEMA,
		"map": map_id,
		"park_sha256": FileAccess.get_sha256(park_path),
		"bake_json_sha256": FileAccess.get_sha256(bake_json),
		"tool_sha256": tool_sha256(),
		"region_size": ParkTerrain.REGION_SIZE,
		"color_bytes": color_bytes,
		"bite_masked": bite_masked,
		"regions": regions_meta,
		"files": files,
	}
	var json_path := out_dir + "/terrain3d_bake.json"
	var f := FileAccess.open(json_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "errors": ["cannot write " + json_path], "info": {}}
	f.store_string(JSON.stringify(info, "  ", true) + "\n")
	f.close()
	return {"ok": true, "errors": [], "info": info}


static func freshness(map_id: String, out_dir := "") -> Array:
	var park_path := "%s/%s.json" % [PARK_DIR, map_id]
	if out_dir.is_empty():
		out_dir = "%s/%s" % [OUT_DIR, map_id]
	var json_path := out_dir + "/terrain3d_bake.json"
	if not FileAccess.file_exists(json_path):
		return ["%s missing: run tools/park_region_bake.gd" % json_path]
	var info = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not info is Dictionary:
		return ["%s does not parse" % json_path]
	var stale: Array = []
	if info.get("schema") != BAKE_SCHEMA:
		stale.append("schema mismatch")
	if info.get("park_sha256") != FileAccess.get_sha256(park_path):
		stale.append("park_sha256 stale")
	if info.get("bake_json_sha256") != FileAccess.get_sha256(out_dir + "/bake.json"):
		stale.append("bake_json_sha256 stale")
	if info.get("tool_sha256") != tool_sha256():
		stale.append("tool_sha256 stale")
	var files: Dictionary = info.get("files", {})
	for fname: String in files:
		if FileAccess.get_sha256(out_dir + "/" + fname) != String(files[fname]):
			stale.append("%s sha256 mismatch" % fname)
	return stale


static func tool_sha256() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for path in TOOL_FILES:
		ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


static func _is_uniform_auto(control_bytes: PackedByteArray) -> bool:
	var ints := control_bytes.to_int32_array()
	for v in ints:
		if v != ParkTerrain.AUTO_BIT:
			return false
	return true


static func _write_zstd(path: String, bytes: PackedByteArray) -> Array:
	var file := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return ["cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())]]
	file.store_buffer(bytes)
	file.close()
	return []
