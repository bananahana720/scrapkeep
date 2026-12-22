extends SceneTree

# The lens never goes under the ground, wherever the player looks. The view rises evenly from steep down to steep
# up, first on made-up ground with a slope or a wall behind the ball, then in every park: where a run starts, at
# the landmark's foot, before its dock, below two sheer walls and at places players reported.
# PLANT --plant-whole-ball -> [flat ground: the lens stays over the ground]
# PLANT --plant-no-ease -> [flat ground: the picture never steps]

const T := preload("res://tests/support/t.gd")
const Walk := preload("res://tools/support/camera_walk.gd")
const Sites := preload("res://tools/support/cliff_sites.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RATES := [60, 90, 120]
const OVER_M := 0.3
# Metres a second the picture may move against the ball, as in camera_rock_test.
const PACE := 18.0
# What a degree of looking up may move the lens and open the picture on level ground, and move it on a slope.
# At top speed the arm is 8.4 m long, and its plain swing alone is 0.147 m a degree.
const LIFT_M := 0.17
const OPEN_DEG := 1.5
const SLOPE_LIFT_M := 0.3
# How far the lens' height may differ between the frame rates at the same angle.
const ALIKE_M := 0.25
# Drops in a road, as x and z: a level view used to put the lens in the bank behind the ball.
const REPORTED := {"park_pit": [Vector2(0, -272), Vector2(0, -187), Vector2(0, -101), Vector2(0, -16), Vector2(0, 68)]}

var t := T.new("camera_ground_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	for steep: float in [0.0, 15.0, 25.0, 35.0, 45.0, 60.0, 84.0]:
		await _made_up(steep)
	await _out_of_cave()
	var drawn := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	for row: Dictionary in ParkDefs.DEFS:
		await _park(row)
	ParkTerrain.draw_regions = drawn
	quit(t.verdict())


func _made_up(steep: float) -> void:
	var width := 12.0 if steep > 0.0 else 200.0
	var rock := Walk.valley(world, width, maxf(steep, 1.0), 2.0)
	await physics_frame
	await physics_frame
	var label := "%d degrees behind the ball" % steep if steep > 0.0 else "flat ground"
	var all := {"low": INF, "aim": 0, "height_rate": 0.0, "wide_rate": 0.0, "pace": 0.0, "whole": 1.0, "note": ""}
	var apart := 0.0
	for speed: float in [0.0, 14.0, 35.0]:
		var first := {}
		for hz: int in RATES:
			var walk := _walk(rock.ground)
			var at := walk.rest_on(Walk.beside(rock.ground, width) if steep > 0.0 else Vector3.UP)
			var out := walk.rise(at, Vector3.RIGHT, 0.0, hz, speed)
			_add(all, out, "%d m/s, %d Hz" % [speed, hz])
			walk.rig.free()
			for step: Array in out.steps:
				first[step[0]] = first.get(step[0], step[1])
				apart = maxf(apart, absf(step[1] - first[step[0]]))
	t.check("%s: the lens stands alike at every frame rate" % label, apart <= ALIKE_M, "%.2f m apart" % apart)
	_over_ground(label, all)
	t.check("%s: the picture never steps" % label, all.pace <= PACE, "%.1f m/s" % all.pace)
	var lift := LIFT_M if steep == 0.0 else SLOPE_LIFT_M
	t.check("%s: the lens rises evenly" % label, all.height_rate <= lift, "%.2f m a degree" % all.height_rate)
	t.check("%s: the picture opens evenly" % label, all.wide_rate <= OPEN_DEG, "%.2f of a degree" % all.wide_rate)
	if steep == 0.0:
		t.check("flat ground: the whole ball stays until 40 degrees", all.whole >= 1.0, "%.0f%%" % (all.whole * 100.0))
	rock.body.free()


# Under a roof the ground answers with the top of the roof. Rolling out from there must not lift the lens on to it.
func _out_of_cave() -> void:
	var rock := StaticBody3D.new()
	for part: Array in [[Vector3(0, -3, 0), Vector3(200, 6, 200)], [Vector3(0, 7.5, -30), Vector3(60, 3, 60)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[1]
		shape.position = part[0]
		rock.add_child(shape)
	world.add_child(rock)
	await physics_frame
	await physics_frame
	var ground := func(x: float, z: float) -> float: return 9.0 if absf(x) < 30.0 and z > -60.0 and z < 0.0 else 0.0
	var high := 0.0
	var pace := 0.0
	for speed: float in [6.0, 14.0, 30.0]:
		for hz: int in RATES:
			var walk := _walk(ground)
			var out := walk.roll(Vector3(0, 1, -25), Vector3(0, 1, 25), speed, Vector3.BACK, -0.3, hz)
			walk.rig.free()
			high = maxf(high, out.high)
			pace = maxf(pace, out.pace)
	t.check("out of a cave: the lens stays under the roof", high < 5.0, "%.1f m over the ball" % high)
	t.check("out of a cave: the picture never steps", pace <= PACE, "%.1f m/s" % pace)
	rock.free()


func _park(row: Dictionary) -> void:
	var ground := ParkTerrain.new()
	root.add_child(ground)
	ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
	await physics_frame
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
	var all := {"low": INF, "aim": 0, "height_rate": 0.0, "wide_rate": 0.0, "pace": 0.0, "whole": 1.0, "note": ""}
	var turn := 0
	for at: Vector2 in _places(row, ground):
		var walk := _walk(height)
		var ball := walk.rest_on(Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y))
		for bearing in 8:
			for speed: float in [0.0, 24.0]:
				turn += 1
				_add(all, walk.rise(ball, Vector3.RIGHT, TAU * bearing / 8.0, RATES[turn % 3], speed, -60.0, 85.0, 90.0, false),
					"%d m/s, %d Hz, bearing %d" % [speed, RATES[turn % 3], bearing * 45])
		walk.rig.free()
	_over_ground(row.map, all)
	ground.free()


func _places(row: Dictionary, ground: ParkTerrain) -> Array[Vector2]:
	var map: Dictionary = Terrain.map_named(row.map, row.stage).park
	var places: Array[Vector2] = [_flat(map.spawn.at), _flat(map.landmark.beacon)]
	if map.landmark.has("bay_dock"):
		places.append(_flat(map.landmark.bay_dock.at))
	for slot: Dictionary in map.landmark.get("gate_slots", []).slice(0, 1):
		places.append(_flat(slot.at))
	for site: Dictionary in Sites.find(ground, 2):
		places.append(Vector2(site.at.x, site.at.z))
	places.append_array(REPORTED.get(row.map, []))
	return places


func _flat(at) -> Vector2:
	return Vector2(at[0], at[at.size() - 1])


func _walk(ground: Callable) -> Walk:
	var walk := Walk.new(world, ground)
	walk.whole_ball = T.plant_active("--plant-whole-ball")
	walk.no_ease = T.plant_active("--plant-no-ease")
	return walk


func _add(all: Dictionary, out: Dictionary, label: String) -> void:
	if out.low < all.low:
		all.low = out.low
		all.note = "%s at %s" % [label, out.where]
	all.aim += out.aim
	for key in ["height_rate", "wide_rate", "pace"]:
		all[key] = maxf(all[key], out[key])
	for step: Array in out.steps:
		if step[0] <= 40:
			all.whole = minf(all.whole, step[3])


func _over_ground(label: String, all: Dictionary) -> void:
	t.check("%s: the lens stays over the ground" % label, all.low >= OVER_M, "lowest %.2f m, %s" % [all.low, all.note])
	t.check("%s: the aim is never touched" % label, all.aim == 0, str(all.aim))
