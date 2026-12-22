extends SceneTree
# A thin skin laid on a concave floor shows bare ground from far off, because far terrain rings bridge the floor.
# sunk_rows lower only the drawn ground there. Ground that no skin covers must stay as baked.

const T := preload("res://tests/support/t.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Stamps := preload("res://src/world/park/park_stamps.gd")
const PARK_DIR := "res://src/world/park"
const SIZE := ParkTerrain.REGION_SIZE

var _t


func _initialize() -> void:
	_t = T.new("park_sunk_ground_test")
	var seen := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		if not (file.begins_with("park_") and file.ends_with(".json")):
			continue
		var park = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [PARK_DIR, file]))
		if not (park is Dictionary and park.has("sunk_rows")):
			continue
		for row: Dictionary in park["sunk_rows"]:
			seen += 1
			var bare := _uncovered(park, row["rect"])
			_t.eq("%s %s lies under a skin with 2 m to spare" % [file, row["id"]], bare, "")
	_t.check("a park sinks ground under a skin", seen > 0)

	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK_DIR + "/park_dam.json"))
	var row: Dictionary = park["sunk_rows"][0]
	var r: Array = row["rect"]
	_t.check("PLANTED: a rect one skin too wide is caught", _uncovered(park, [r[0] - 20, r[1], r[2], r[3]]) != "")
	for bad: Dictionary in [{"rect": [0, 0, 5], "drop_m": 1}, {"rect": [0, 0, 5, 0], "drop_m": 1}, {"rect": [0, 0, 5, 5], "drop_m": 0}]:
		var broken := park.duplicate(true)
		broken["sunk_rows"].append(bad.merged({"id": "bad"}))
		_t.check("PLANTED: schema refuses %s" % bad, ParkSchema.validate(broken).any(func(e): return e["id"] == "bad"))

	var map := ParkMap.new(PARK_DIR + "/park_dam.json")
	var sunk: Array = ParkTerrain.build_region_maps("park_dam", map)["regions"]
	map.park.erase("sunk_rows")
	var plain: Array = ParkTerrain.build_region_maps("park_dam", map)["regions"]
	var wrong := 0
	var lowered := 0
	for k in sunk.size():
		var at: Vector2i = sunk[k][0] * SIZE
		var a: PackedFloat32Array = sunk[k][1].get_data().to_float32_array()
		var b: PackedFloat32Array = plain[k][1].get_data().to_float32_array()
		for i in a.size():
			var x := at.x + i % SIZE
			var z := at.y + i / SIZE
			var inside: bool = x >= r[0] and x <= r[0] + r[2] and z >= r[1] and z <= r[1] + r[3]
			lowered += int(inside)
			wrong += int(absf(b[i] - a[i] - (float(row["drop_m"]) if inside else 0.0)) > 0.01)
	_t.eq("only the drawn ground inside the rect moves, by drop_m", wrong, 0)
	_t.eq("the whole rect moves", lowered, int((r[2] + 1) * (r[3] + 1)))
	quit(_t.verdict())


# The first 2 m cell of the rect, grown by 2 m, that no dressed drape row covers.
func _uncovered(park: Dictionary, rect: Array) -> String:
	var skins := []
	for row: Dictionary in park["park_rows"]:
		if row.get("fit", "") == "drape" and String(row.get("recipe", "")) != "":
			skins.append(Stamps.frame(row))
	for z in range(int(rect[1]) - 2, int(rect[1] + rect[3]) + 3, 2):
		for x in range(int(rect[0]) - 2, int(rect[0] + rect[2]) + 3, 2):
			if not skins.any(func(f): return Stamps.inside(f, x, z)):
				return "bare at (%d, %d)" % [x, z]
	return ""
