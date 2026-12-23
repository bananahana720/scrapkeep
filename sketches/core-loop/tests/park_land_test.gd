extends SceneTree

# A park's own land (src/world/park/park_land.gd): each row does what it says, whole lines and single spots agree,
# and the schema turns down a row that could not be built.
#   --plant-rough: the road's own height is left out of the check line, which must fail

const T := preload("res://tests/support/t.gd")
const ParkLand := preload("res://src/world/park/park_land.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const RING := [[0, 200, 40, 10], [-200, 0, 20, 30], [0, -200, 10, 40], [200, 0, 20, 30], [0, 200, 40, 10]]
const PARK := {
	"way_rows": [{"id": "ring", "points": RING}],
	"land_rows": [
		{"id": "floor", "op": "valley", "way": "ring", "soft_m": 30, "every": 3},
		{"id": "edge", "op": "wall", "way": "ring", "from_m": 20, "over_m": 50, "rise": 1.0},
		{"id": "mound", "op": "hill", "at": [0, 0], "up_m": 12, "radius_m": 60},
		{"id": "yard", "op": "pad", "at": [80, 0], "y": 25, "radius_m": 20, "soft_m": 10},
		{"id": "lane", "op": "road", "points": [[-60, -60, 30], [-60, 60, 50]], "half_m": 8, "bank": 1.0, "dish_m": 0},
		{"id": "bed", "op": "road", "way": "ring", "every": 2, "half_m": 10, "bank": 1.4, "dish_m": 2},
	],
}

var _t := T.new("park_land_test")


func _initialize() -> void:
	var land := ParkLand.new(PARK)
	var way := ParkLand.way(PARK, "ring")
	_t.check("a way has its steps and closes", way.size() == 4 * ParkLand.STEPS + 1 and way[0] == way[-1], str(way.size()))
	var through := range(5).all(func(i): return range(4).all(func(k): return is_equal_approx(way[i * ParkLand.STEPS][k], RING[i][k])))
	_t.check("the curve goes through every given point, speed too", through)
	var turn := 0.0
	for i in way.size() - 1:
		var a := _dir(way, posmod(i - 1, way.size() - 1))
		turn = maxf(turn, absf(a.angle_to(_dir(way, i))))
	_t.check("the curve has no corner, not even where it closes", turn < deg_to_rad(20.0), "%.1f deg" % rad_to_deg(turn))

	_t.check("a yard is level at its height", absf(land.height(80, 0) - 25.0) < 0.01 and absf(land.height(92, 10) - 25.0) < 0.01)
	var lane := land.height(-60, 0)
	if "--plant-rough" in OS.get_cmdline_user_args():
		lane += 3.0
	_t.check("a road has its own height, halfway too", absf(lane - 40.0) < 0.01, "%.2f" % lane)
	var side := land.height(-60 + 12, 0)
	_t.check("beside a road the ground may leave it by its bank only", absf(side - 40.0) <= 4.01, "%.2f" % side)
	_t.check("a bed is a hollow round its way", land.height(0, -200) < land.height(0, -191) - 1.0,
		"%.2f and %.2f" % [land.height(0, -200), land.height(0, -191)])
	_t.check("the hill stands up", land.height(0, 0) > land.height(30, -60) + 6.0)
	_t.check("outside a closed way the ground rises", land.height(0, -290) > land.height(0, -230) + 25.0,
		"%.1f and %.1f" % [land.height(0, -230), land.height(0, -290)])

	var whole := land.lay(-300.0, 50.0, 13)
	var same := true
	for j in 13:
		for i in 13:
			same = same and absf(whole[j * 13 + i] - land.height(-300 + 50 * i, -300 + 50 * j)) < 0.0001
	_t.check("a whole square and single spots agree", whole.size() == 169 and same)
	_t.check("the same land twice is the same to the last bit", land.lay(-300.0, 50.0, 13) == whole)
	_t.check("a park without rows has no land of its own", ParkLand.new({}).empty())

	_t.check("the schema takes these rows", _errors(PARK).is_empty(), str(_errors(PARK)))
	for bad in [["no such way", {"id": "x", "op": "valley", "way": "nowhere", "soft_m": 30}],
			["a road of its own and along a way", {"id": "x", "op": "road", "way": "ring", "points": [[0, 0, 0], [1, 1, 1]], "half_m": 8, "bank": 1, "dish_m": 0}],
			["a road along nothing", {"id": "x", "op": "road", "half_m": 8, "bank": 1, "dish_m": 0}],
			["an unknown kind", {"id": "x", "op": "volcano"}],
			["a missing size", {"id": "x", "op": "pad", "at": [0, 0], "y": 3, "soft_m": 4}],
			["a road with no width", {"id": "x", "op": "road", "points": [[0, 0, 0], [1, 1, 1]], "half_m": 0, "bank": 1, "dish_m": 0}],
			["a point without its height", {"id": "x", "op": "road", "points": [[0, 0], [1, 1]], "half_m": 4, "bank": 1, "dish_m": 0}]]:
		_t.check("the schema turns down " + bad[0], not _errors({"way_rows": PARK.way_rows, "land_rows": [bad[1]]}).is_empty())
	quit(_t.verdict())


func _dir(way: Array, i: int) -> Vector2:
	return Vector2(way[i][0], way[i][1]).direction_to(Vector2(way[i + 1][0], way[i + 1][1]))


func _errors(park: Dictionary) -> Array:
	return ParkSchema.land_errors(park)
