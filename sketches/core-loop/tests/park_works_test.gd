extends SceneTree

# A park's `works` rows say where a mine drove, spilled and dripped. tools/park_works.gd bakes them into the map
# the ground shader reads. Baked here on made-up ground: one bench, 20 m above the next.

# PLANT --plant-flat -> [a bench lip is marked on the upper bench alone]
# PLANT --plant-off-road -> [a haul road is marked from its centre out]
# PLANT --plant-swap -> [spill and salt lie where their rows say]

const Works := preload("res://tools/park_works.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const T := preload("res://tests/support/t.gd")

const PIT := "res://src/world/park/park_pit.json"
const LIP_Z := 40.0
const BENCH_M := 20.0

var t := T.new("park_works_test")
var _map := PackedByteArray()


func _initialize() -> void:
	var road_x := 60.0 if T.plant_active("--plant-off-road") else 0.0
	var works := {"origin": [-512, -512], "rows": [
		{"id": "road", "kind": "haul", "points": [[road_x, -200], [road_x, 0]], "width_m": 16},
		{"id": "pair", "kind": "track", "points": [[-100, -200], [-100, 0]]},
		{"id": "ore", "kind": "brine" if T.plant_active("--plant-swap") else "spill", "at": [100, -100], "size": [40, 20]},
		{"id": "salt", "kind": "brine", "at": [200, -100], "size": [40, 20]},
		{"id": "round", "kind": "holes", "at": [300, -100], "size": [40, 20]},
	]}
	_map = Works.bake(works, _bench())
	t.eq("two layers of four bytes", _map.size(), Works.SIDE * Works.SIDE * 4 * 2)
	_marks()
	_lip()
	_schema()
	quit(t.verdict())


func _bench() -> PackedFloat32Array:
	var ground := PackedFloat32Array()
	ground.resize(Works.GROUND_SIDE * Works.GROUND_SIDE)
	if T.plant_active("--plant-flat"):
		return ground
	for z in Works.GROUND_SIDE:
		for x in Works.GROUND_SIDE:
			ground[z * Works.GROUND_SIDE + x] = BENCH_M if z * Works.GROUND_STEP - Works.GROUND_HALF <= LIP_Z else 0.0
	return ground


func _at(layer: int, channel: int, x: float, z: float) -> float:
	var cell := Vector2i(floori(x) + 512, floori(z) + 512)
	return _map[(layer * Works.SIDE * Works.SIDE + cell.y * Works.SIDE + cell.x) * 4 + channel] / 255.0


func _marks() -> void:
	t.check("a haul road is marked from its centre out", _at(0, 0, 0, -100) < 0.05 and absf(_at(0, 0, 8, -100) - 0.5) < 0.05
		and _at(0, 0, 20, -100) == 1.0, "%.2f %.2f %.2f" % [_at(0, 0, 0, -100), _at(0, 0, 8, -100), _at(0, 0, 20, -100)])
	t.check("a pair of tracks is marked apart from the roads", _at(0, 1, -100, -100) < 0.08 and _at(0, 0, -100, -100) == 1.0)
	t.check("spill and salt lie where their rows say", _at(0, 2, 100, -100) > 0.9 and _at(0, 3, 100, -100) == 0.0
		and _at(0, 3, 200, -100) > 0.9 and _at(0, 2, 200, -100) == 0.0)
	t.check("a drilled field fills its rectangle and nothing else", _at(1, 2, 300, -100) == 1.0 and _at(1, 2, 282, -92) == 1.0
		and _at(1, 2, 322, -100) == 0.0 and _at(1, 2, 300, -88) == 0.0 and _at(0, 2, 300, -100) == 0.0)
	t.check("a patch ends at its size", _at(0, 2, 124, -100) == 0.0 and _at(0, 2, 100, -87) == 0.0)


func _lip() -> void:
	var edge := _at(1, 1, 0, LIP_Z - 1.0)
	var back := _at(1, 1, 0, LIP_Z - 7.0)
	var below := _at(1, 1, 0, LIP_Z + 8.0)
	t.check("a bench lip is marked on the upper bench alone", edge < 0.15 and back > 0.35 and back < 0.75 and below == 1.0,
		"edge %.2f, 7 m back %.2f, below %.2f" % [edge, back, below])


func _schema() -> void:
	var park: Dictionary = ParkSchema.load_park(PIT)["data"]
	t.check("the Pit's own rows are sound", park.works.rows.size() > 0 and _refused(park, {}).is_empty(), str(_refused(park, {})))
	for bad: Array in [
		["a road without a width", {"id": "x", "kind": "haul", "points": [[0, 0], [1, 1]]}],
		["a road of one point", {"id": "x", "kind": "track", "points": [[0, 0]]}],
		["a spill without a size", {"id": "x", "kind": "spill", "at": [0, 0]}],
		["a kind nobody draws", {"id": "x", "kind": "lava", "at": [0, 0], "size": [4, 4]}],
	]:
		t.check("refuses %s" % bad[0], not _refused(park, bad[1]).is_empty())


func _refused(park: Dictionary, extra: Dictionary) -> Array:
	var copy := park.duplicate(true)
	if not extra.is_empty():
		copy.works.rows.append(extra)
	var before := ParkSchema.validate(park).size() if not extra.is_empty() else 0
	return ParkSchema.validate(copy).slice(before)
