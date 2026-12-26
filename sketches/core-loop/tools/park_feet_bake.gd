extends SceneTree

# Bakes a park's ground anew and rounds the feet of its steep slopes (support/park_feet.gd). It comes right after
# park_bake.gd, and only for the parks that scripts/park-bakes.mjs names: in the Sinkhole a ball loses far less at the
# feet, in the Flume it was thrown more often. feet.json says what the round was made from.
#   godot --headless --path . -s res://tools/park_feet_bake.gd -- --map=park_sinkhole

const ParkBake := preload("res://tools/park_bake.gd")
const ParkFeet := preload("res://tools/support/park_feet.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const PROPS_DIR := "res://src/world/park/props/"
const WORK_MACHINES := "res://src/presentation/work_machine_rows.json"
# How wide the ground is kept for a thing whose row names no size.
const MACHINE_M := 16.0
const TOOL_FILES := [
	"res://tools/park_feet_bake.gd",
	"res://tools/support/park_feet.gd",
]


func _initialize() -> void:
	var map := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--map="):
			map = word.trim_prefix("--map=")
	var problem := _bake(map) if not map.is_empty() else "pass --map=<map_id>"
	if not problem.is_empty():
		printerr("park_feet_bake: ", problem)
	quit(0 if problem.is_empty() else 1)


func _bake(map: String) -> String:
	var layout := "%s/%s.json" % [ParkBake.PARK_DIR, map]
	var dir := "%s/%s" % [ParkBake.OUT_DIR, map]
	# From the start: a ground that is rounded already would be rounded twice.
	var baked := ParkBake.bake(layout, dir)
	if not baked["ok"]:
		return "\n".join(baked["errors"])
	var file := FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var ground := file.get_buffer(ParkBake.SIDE * ParkBake.SIDE * 4).to_float32_array()
	file.close()
	var before := ground.duplicate()
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(layout))
	ParkFeet.round_off(ground, FileAccess.get_file_as_bytes(dir + "/holes.bin"), ParkFeet.stands_of(park) + ParkFeet.stands_of(spots(map)) + ParkFeet.stands_of({"placed": placed(map)}))
	file = FileAccess.open_compressed(dir + "/ground.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null or not file.store_buffer(ground.to_byte_array()):
		return "ground.bin cannot be written"
	file.close()
	var info: Dictionary = baked["info"]
	info["files"]["ground.bin"] = FileAccess.get_sha256(dir + "/ground.bin")
	if not _write(dir + "/bake.json", info):
		return "bake.json cannot be written"
	var raised := 0
	for k in ground.size():
		raised += int(ground[k] > before[k] + ParkFeet.LEAST_M)
	print("park_feet_bake: %s, %.1f ha filled" % [map, raised * ParkBake.STEP * ParkBake.STEP / 10000.0])
	var note := {
		"map": map,
		"bake_json_sha256": FileAccess.get_sha256(dir + "/bake.json"),
		"stands_sha256": stands_sha256(map),
		"placed_sha256": placed_sha256(map),
		"tool_sha256": _tool_sha256(),
	}
	return "" if _write(dir + "/feet.json", note) else "feet.json cannot be written"


static func _write(path: String, what: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(what, "  ", true) + "\n")


static func _tool_sha256() -> String:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	for path: String in TOOL_FILES:
		sum.update(FileAccess.get_file_as_bytes(path))
	return sum.finish().hex_encode()


# Where the park's machines stand: the file beside its layout, and the machines at work.
static func spots(map: String) -> Dictionary:
	var path := "%s%s.json" % [PROPS_DIR, map]
	var props: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	props.erase("templates")
	props.erase("litter")
	var works: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WORK_MACHINES))["maps"]
	props["work_machines"] = works.get(map, []).map(func(row): return _room(row["at"]))
	return props


# What park_defs.gd puts into the park: devices, housings, the relic and the finds.
static func placed(map: String) -> Array:
	var out := []
	for row in ParkDefs.PARK_PLACEMENTS.get(map, []) + ParkDefs.HOUSING_PROPS.get(map, []):
		out.append(_room(row["at"]))
	if ParkDefs.PARK_RELIC_SPOTS.has(map):
		out.append(_room(ParkDefs.PARK_RELIC_SPOTS[map]))
	for find in ParkDefs.WORLD_FINDS.values():
		if find["map"] == map:
			for spot in find["spots"]:
				out.append(_room(spot["at"]))
	return out


static func _room(at) -> Dictionary:
	return {"at": [float(at[0]), float(at[1])], "size": [MACHINE_M, 0.0, MACHINE_M]}


# sha256 over spots(). scripts/park-bakes.mjs works out the same sum.
static func stands_sha256(map: String) -> String:
	var cm := PackedStringArray()
	_places(spots(map), cm)
	return ",".join(cm).sha256_text()


# sha256 over placed(). tests/park_feet_test.gd asks whether it still holds.
static func placed_sha256(map: String) -> String:
	return str(placed(map)).sha256_text()


static func _places(what, cm: PackedStringArray) -> void:
	if what is Dictionary:
		if what.get("at") is Array:
			var size = what.get("size")
			for value in what["at"] + (size if size is Array else []) + [what.get("yaw_deg", 0.0)]:
				if value is float or value is int:
					cm.append(str(floori(value * 100.0 + 0.5)))
		what = what.values()
	if what is Array:
		for each in what:
			_places(each, cm)
