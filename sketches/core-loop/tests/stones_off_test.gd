extends SceneTree

# "stones_off_m" on a ground row keeps loose stones off its footprint and that many metres round it.
# In every park of the stage table, with one such row of the test's own laid where stones are:
#   - no stone has its middle on the row or within the margin, and there were some before;
#   - every other stone lies exactly where it lay.
# A margin that is not kept and a stone that moves must be caught. On flat ground high up, so that
# no stone is missing for a slope or for the open sky below a park.

const T := preload("res://tests/support/t.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Scatter := preload("res://src/world/scatter.gd")

const PARK := "res://src/world/park/%s.json"
const MARGIN_M := 4.5
# A stone's size counts only for how deep it sinks, so one box does for all kinds.
const BOX := AABB(Vector3.ONE * -0.5, Vector3.ONE)
const HIGH_M := 1000.0
# Turned and longer than wide, so a footprint laid the wrong way round shows.
const ROW := {"id": "stones_off", "element": "ground", "landform": "slickrock", "society": "none", "at": [0, 0], "y": null,
	"size": [70, 0.01, 30], "yaw_deg": 25, "verb": "roll", "ride_fact": "", "home": "", "recipe": "", "stamp": "", "hole": false,
	"budget": "landform", "routes": [], "fragment": ""}

var _t := T.new("stones_off_test")


func _initialize() -> void:
	var parks := {}
	for def: Dictionary in ParkDefs.DEFS:
		parks[String(def["map"])] = true
	_t.eq("six parks", parks.size(), 6)
	for park: String in parks:
		_park(park)
	quit(_t.verdict())


func _park(park: String) -> void:
	var own = ParkMap.new(PARK % park)
	var before := _stones(own)
	var row := ROW.duplicate(true)
	var middle := _nearest(before, own.play_rect.get_center())
	row["at"] = [middle.x, middle.y]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK % park))
	data["park_rows"].append(row)
	row["stones_off_m"] = 0
	var bare := _stones(_map(data))
	row["stones_off_m"] = MARGIN_M
	var after := _stones(_map(data))

	var on_row := _within(before, row, 0.0)
	var near := _within(before, row, MARGIN_M)
	_t.check("%s: stones lay on the row and in the margin round it" % park, on_row > 0 and near > on_row, "%d and %d of %d" % [on_row, near, before.size()])
	_t.eq("%s: none lies there now" % park, _within(after, row, MARGIN_M), 0)
	_t.eq("%s: every other stone lies where it lay" % park, _strayed(before, after, row), 0)
	_t.check("%s: a margin that is not kept is caught" % park, _within(bare, row, MARGIN_M) == near - on_row)
	after[after.size() >> 1].origin.x += 0.01
	_t.check("%s: one stone that moves a centimetre is caught" % park, _strayed(before, after, row) > 0)


func _map(data: Dictionary):
	var path := "user://stones_off.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var map = ParkMap.new(path)
	if not map.ok:
		_t.check("the park with the test's row passes the schema", false, str(map.errors.slice(0, 3)))
	return map


# Every loose stone of a park, in the order it is laid.
func _stones(map) -> Array[Transform3D]:
	var flat := func(x: float, z: float, _r: float) -> Vector3: return Vector3(x, HIGH_M, z)
	var out: Array[Transform3D] = []
	var side := int(2.0 * ParkTerrain.HALF / ParkTerrain.TILE_M)
	for kind: Dictionary in Scatter.park_rows(map):
		for i in side:
			for j in side:
				out.append_array(Scatter.chunk_transforms(kind, map, flat, BOX, i, j, []))
	return out


func _nearest(stones: Array[Transform3D], to: Vector2) -> Vector2:
	var best := Vector2.INF
	for s in stones:
		var at := Vector2(s.origin.x, s.origin.z)
		if at.distance_squared_to(to) < best.distance_squared_to(to):
			best = at
	return best


func _within(stones: Array[Transform3D], row: Dictionary, margin: float) -> int:
	return stones.filter(func(s: Transform3D) -> bool: return ParkMap.footprint_contains(row, Vector2(s.origin.x, s.origin.z), margin)).size()


# Stones that differ between the two lists once the row's own are left out of the first.
func _strayed(before: Array[Transform3D], after: Array[Transform3D], row: Dictionary) -> int:
	var rest := before.filter(func(s: Transform3D) -> bool: return not ParkMap.footprint_contains(row, Vector2(s.origin.x, s.origin.z), MARGIN_M))
	var strayed := absi(rest.size() - after.size())
	for i in mini(rest.size(), after.size()):
		strayed += 1 if rest[i] != after[i] else 0
	return strayed
