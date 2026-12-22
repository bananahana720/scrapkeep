extends SceneTree

# Ground laid to its own height (stamp "lay"): a road cuts and fills to its line, a section replaces what is there, a
# slice stays in its slice, and a row that says something the stamp cannot do is refused.

const ParkLay := preload("res://src/world/park/park_lay.gd")
const T := preload("res://tests/support/t.gd")

const ROAD := {"path": [[0, 0, 10], [0, 100, 30]], "half_m": 5, "dish_m": 1, "bank": 1.0}
const CRATER := {"path": [[0, 0, 0]], "section": [[0, 8], [50, 8], [100, 40]], "blend_m": 20}

var _t := T.new("park_lay_test")


func _initialize() -> void:
	var road := ParkLay.prepare(ROAD)
	_is("a road lies on its line over low ground", road, 0.0, 50.0, 0.0, 20.0)
	_is("and cuts its line through high ground", road, 0.0, 50.0, 80.0, 20.0)
	_is("its edge lies a dish higher", road, 5.0, 50.0, 0.0, 21.0)
	_is("the fill falls at its bank", road, 15.0, 50.0, 0.0, 11.0)
	_is("the cut climbs at its bank", road, 15.0, 50.0, 80.0, 31.0)
	_is("ground the bank has met stays", road, 60.0, 50.0, 20.5, 20.5)

	var crater := ParkLay.prepare(CRATER)
	_is("a section replaces the ground", crater, 75.0, 0.0, 200.0, 24.0)
	_is("it fades out over its blend", crater, 110.0, 0.0, 0.0, 20.0)
	_is("nothing past the blend", crater, 121.0, 0.0, 3.0, 3.0)

	var slice := ParkLay.prepare(CRATER.merged({"sector": [80, 100, 0]}))
	_is("a slice toward +x is laid", slice, 40.0, 0.0, 3.0, 8.0)
	_is("the other side is not", slice, -40.0, 0.0, 3.0, 3.0)
	var over := ParkLay.prepare(CRATER.merged({"sector": [350, 370, 0]}))
	_is("a slice may cross +z", over, 0.0, 40.0, 3.0, 8.0)

	var ring := ParkLay.prepare({"path": [[0, 0, 34]], "ring_m": 200, "half_m": 10, "bank": 1.0})
	_is("a ring is a road round its point", ring, 200.0, 0.0, 0.0, 34.0)
	_is("the middle of a ring is left alone", ring, 0.0, 0.0, 7.0, 7.0)

	var hall := ParkLay.prepare({"path": [[-20, 0, 9], [20, 0, 9]], "section": [[0, 0], [10, 0]], "blend_m": 1, "square": true})
	_is("a square line reaches its corners", hall, 29.0, 9.0, 0.0, 9.0)
	var row := ParkLay.prepare({"path": [[-20, 0, 9], [20, 0, 9]], "section": [[0, 0], [10, 0]], "blend_m": 1})
	_is("a round one does not", row, 29.0, 9.0, 0.0, 0.0)

	var slant := {"path": [[-14, -14, 9], [14, 14, 9]], "section": [[0, 0], [20, 0]], "blend_m": 1, "square": true}
	for lay in [ROAD, CRATER, slant]:
		_t.check("its bounds hold all of it", _spill(ParkLay.prepare(lay)) == 0, "%d places outside" % _spill(ParkLay.prepare(lay)))

	for good in [ROAD, CRATER]:
		_t.check("a sound row has no problem", ParkLay.problem(good) == "", ParkLay.problem(good))
	for bad: Dictionary in [ROAD.merged({"wide_m": 3}), ROAD.merged({"half_m": -1}, true), ROAD.merged({"path": []}, true),
			ROAD.merged({"path": [[0, 0]]}, true), ROAD.merged({"section": [[0, 0], [5, 1]]}), {"path": [[0, 0, 0]], "half_m": 5},
			ROAD.merged({"sector": [0, 90, 5]}), CRATER.merged({"sector": [0, 90]}), CRATER.merged({"square": true})]:
		_t.check("refused: %s" % str(bad), ParkLay.problem(bad) != "", "no problem found")
	quit(_t.verdict())


func _is(label: String, lay: Dictionary, x: float, z: float, ground: float, want: float) -> void:
	var got := ParkLay.height(lay, x, z, ground)
	_t.check(label, absf(got - want) < 0.05, "%.2f, wanted %.2f" % [got, want])


# How many places outside its bounds this row would change.
func _spill(lay: Dictionary) -> int:
	var box := ParkLay.bounds(lay)
	var out := 0
	for x in range(-240, 241, 2):
		for z in range(-240, 341, 2):
			if (x < box[0] or z < box[1] or x > box[2] or z > box[3]) and ParkLay.height(lay, x, z, 1.0) != 1.0:
				out += 1
	return out
