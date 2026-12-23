extends SceneTree
# The rock between the roads of a cave (src/world/park/park_rock.gd): roads and rooms stay flat and open, the rock stands
# between them, and a wall to ride carries a ball up to its height at no more than 45 degrees. A park without rock_rows
# keeps every height it had.

const T := preload("res://tests/support/t.gd")
const ParkRock := preload("res://src/world/park/park_rock.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const PARK_DIR := "res://src/world/park"
const BED_Y := -80.0
const HIGH_M := 30.0
const PARK_ROWS := [{"id": "a", "at": [-200, 0]}, {"id": "b", "at": [200, 0]}]
const BLOCK := {"id": "rock", "box": [-150, -150, 150, 150], "high_m": HIGH_M, "ride_m": 6, "bed": [[-800, BED_Y], [800, BED_Y]],
	"roads": [{"rows": ["a", "b"], "half_m": 15}], "rooms": [{"at": [0, 40], "r": 30}], "sides": [{"at": [-90, 70], "r": 12}]}

var _t


func _initialize() -> void:
	_t = T.new("park_rock_test")
	_walls()
	_block()
	_without_rows()
	_parks()
	quit(_t.verdict())


func _steepest(ride_m: float, up_to_m: float) -> float:
	var worst := 0.0
	for k in 400:
		var into := k * 0.05
		if ParkRock.rise(into + 0.05, ride_m) > up_to_m:
			break
		worst = maxf(worst, (ParkRock.rise(into + 0.05, ride_m) - ParkRock.rise(into, ride_m)) / 0.05)
	return worst


func _walls() -> void:
	_t.check("the foot of a wall starts level", ParkRock.rise(0.1) < 0.01 and ParkRock.rise(0.1, 6.0) < 0.01)
	_t.check("a wall to ride is never steeper than 45 degrees up to its height", _steepest(6.0, 6.0) <= 1.001, str(_steepest(6.0, 6.0)))
	_t.check("PLANTED: a wall that nobody rides is steeper", _steepest(0.0, 6.0) > 1.001, str(_steepest(0.0, 6.0)))
	_t.check("both walls stand steep above that", ParkRock.rise(16.0, 6.0) - ParkRock.rise(15.0, 6.0) > 3.0 and ParkRock.rise(16.0) - ParkRock.rise(15.0) > 3.0)
	for ride: float in [0.0, 6.0]:
		_t.check("the wall to %d m bends upright without an edge" % ride, _sharpest(ride) < 0.06, "%.3f" % _sharpest(ride))
		_t.check("and stands over 60 m high within the rock's core", ParkRock.rise(ParkRock.CORE_M + maxf(ride - ParkRock.RIDE_FOOT_M, 0.0), ride) > 60.0)


# The greatest change of the wall's angle, in radians, from one step of 10 cm to the next, above the height where it bends upright.
func _sharpest(ride_m: float) -> float:
	var worst := 0.0
	var last := NAN
	for k in 200:
		var up := ParkRock.rise(k * 0.1, ride_m)
		var angle := atan2(ParkRock.rise(k * 0.1 + 0.1, ride_m) - up, 0.1)
		if up > ParkRock.UPRIGHT_FROM_M - 2.0 and not is_nan(last):
			worst = maxf(worst, absf(angle - last))
		last = angle
	return worst


func _laid(block: Dictionary) -> PackedFloat32Array:
	var ground := PackedFloat32Array()
	ground.resize(ParkRock.SIDE * ParkRock.SIDE)
	ground.fill(BED_Y)
	ParkRock.lay(ground, {"park_rows": PARK_ROWS, "rock_rows": [block]})
	return ground


static func _at(ground: PackedFloat32Array, x: float, z: float) -> float:
	return ground[roundi((z + ParkRock.HALF) / ParkRock.STEP) * ParkRock.SIDE + roundi((x + ParkRock.HALF) / ParkRock.STEP)] - BED_Y


# How far the ground stands over the floor at its highest inside the open places of BLOCK.
static func _in_the_way(ground: PackedFloat32Array) -> float:
	var worst := 0.0
	for x in range(-200, 201, 2):
		for z in range(-10, 11, 2):
			worst = maxf(worst, _at(ground, x, z))
	for room: Vector3 in [Vector3(0, 40, 24), Vector3(-90, 70, 8)]:
		for x in range(-int(room.z), int(room.z) + 1, 2):
			for z in range(-int(room.z), int(room.z) + 1, 2):
				if Vector2(x, z).length() < room.z:
					worst = maxf(worst, _at(ground, room.x + x, room.y + z))
	return worst


func _block() -> void:
	var ground := _laid(BLOCK)
	_t.check("the road, the room and the side room stay open", _in_the_way(ground) < 0.3, "%.2f m" % _in_the_way(ground))
	_t.check("the way into the side room is open", _at(ground, -90, 40) < 0.3, "%.2f m" % _at(ground, -90, 40))
	_t.check("the rock stands between them", absf(_at(ground, 80, 80) - HIGH_M) < 4.0, "%.2f m" % _at(ground, 80, 80))
	_t.eq("nothing outside the box changes", _at(ground, 170, 80), 0.0)
	_niche(ground)
	var narrow := BLOCK.duplicate(true)
	narrow["roads"][0]["half_m"] = 4
	_t.check("PLANTED: a road cut too narrow is caught", _in_the_way(_laid(narrow)) >= 0.3)


# A niche across the rock, and one cut into an older cliff.
func _niche(plain: PackedFloat32Array) -> void:
	var cut := BLOCK.merged({"niches": [{"points": [[60, 50], [60, 120]], "half_m": 10}]})
	var ground := _laid(cut)
	var worst := 0.0
	for x in range(50, 71, 2):
		for z in range(50, 121, 2):
			worst = maxf(worst, _at(ground, x, z))
	_t.check("a niche is open over its whole width", worst < 0.3 and _at(plain, 60, 90) > 20.0, "%.2f m, %.2f m without it" % [worst, _at(plain, 60, 90)])
	_t.check("and the rock beside it stands as high as before", _at(ground, 86, 90) == _at(plain, 86, 90) and _at(ground, 86, 90) > 20.0, "%.2f m" % _at(ground, 86, 90))
	var cliff := PackedFloat32Array()
	cliff.resize(ParkRock.SIDE * ParkRock.SIDE)
	cliff.fill(BED_Y + 100.0)
	ParkRock.lay(cliff, {"park_rows": PARK_ROWS, "rock_rows": [cut]})
	_t.check("it is cut out of an older cliff too", _at(cliff, 60, 90) < 0.3 and _at(cliff, 100, 90) == 100.0, "%.2f m" % _at(cliff, 60, 90))


func _without_rows() -> void:
	var before := PackedFloat32Array()
	before.resize(ParkRock.SIDE * ParkRock.SIDE)
	for k in before.size():
		before[k] = BED_Y + float((k * 7919) % 1009) * 0.031
	var without := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		var park = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [PARK_DIR, file])) if file.begins_with("park_") and file.ends_with(".json") else null
		if not park is Dictionary or park.has("rock_rows"):
			continue
		without += 1
		var ground := before.duplicate()
		ParkRock.lay(ground, park)
		_t.check("%s has no rock_rows and keeps every height" % file, ground == before)
		var planted := before.duplicate()
		ParkRock.lay(planted, park.merged({"park_rows": PARK_ROWS, "rock_rows": [BLOCK]}, true))
		_t.check("PLANTED: one row in %s changes heights" % file, planted != before)
	_t.check("there are parks without rock_rows", without > 0, str(without))


func _parks() -> void:
	var seen := 0
	for file in DirAccess.get_files_at(PARK_DIR):
		var park = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [PARK_DIR, file])) if file.begins_with("park_") and file.ends_with(".json") else null
		if not (park is Dictionary and park.has("rock_rows")):
			continue
		seen += 1
		var broken: Array[Dictionary] = [{"box": [0, 0, 0, 5]}, {"high_m": 0}, {"bed": [[0, 1]]}, {"roads": [{"rows": ["nowhere", "no"], "half_m": 5}]},
			{"roads": [{"points": [[0, 0], [5, 5]], "half_m": 0}]}, {"rooms": [{"at": [0, 0]}]},
			{"niches": [{"points": [[0, 0]], "half_m": 5}]}]
		for fault in broken:
			var bad: Dictionary = park.duplicate(true)
			bad["rock_rows"].append(park["rock_rows"][0].merged(fault, true).merged({"id": "bad"}, true))
			_t.check("PLANTED: %s refuses %s" % [file, fault], ParkSchema.validate(bad).any(func(e): return e["id"] == "bad"))
	_t.check("a park has rock between its roads", seen > 0)
