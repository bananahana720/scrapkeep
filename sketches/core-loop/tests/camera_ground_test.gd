extends SceneTree
# guards: src/movement/chase_camera.gd forget_lens _ground_along _give_way _under_roof frame_pod _frame_ball

# The lens never goes under the ground, wherever the player looks, unless a wall stands behind the ball: there it
# keeps its distance in the rock, which the game does not draw from behind. The view rises evenly from steep down to steep
# up, first on made-up ground with a slope or a wall behind the ball, then in every park: where a run starts, at
# the landmark's foot, before its dock, below two sheer walls and at places players reported.
# PLANT --plant-whole-ball -> [flat ground: the lens stays over the ground]
# PLANT --plant-high-ground -> [most of the ball stays in sight up to 20 degrees up]
# PLANT --plant-over-drop -> [over the edge and down: most of the ball stays in sight up to 20 degrees up]
# PLANT --plant-no-ease -> [flat ground: the picture never steps]
# PLANT --plant-low-lens -> [before a sheer wall the ball leaves the crosshair free]
# PLANT --plant-no-ground -> [45 degrees, the ball rolls to the wall: the lens stays over the ground]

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
# A ball that rolls to a wall at 16 m/s brings the wall to the lens as fast.
const ROLL_PACE := 20.0
# What a degree of looking up may move the lens and open the picture on level ground, and move it on a slope.
# At top speed the arm is 8.4 m long, and its plain swing alone is 0.147 m a degree.
const LIFT_M := 0.17
const OPEN_DEG := 1.5
# Before a wall the ground a lens stands over begins and ends as the ball rolls by.
const OPEN_WALL_DEG := 2.1
const SLOPE_LIFT_M := 0.3
# How far the lens' height may differ between the frame rates at the same angle.
const ALIKE_M := 0.25
# Degrees the ball may reach over the crosshair. In the open, beside the ball's shoulder, it is 2.
const COVERS_DEG := 2.5
# How far the lens may go back the way it came from one picture to the next.
const HOP_M := 0.08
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
	# How high over the ball the lens may go, looking 17 degrees down at the most.
	for wall: Array in [[45.0, 4.0], [50.0, 5.0], [55.0, 5.0], [60.0, 4.2], [65.0, 4.2], [84.0, 4.2]]:
		await _rolled_to(wall[0], wall[1])
	await _at_wall()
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
	t.check("%s: the picture opens evenly" % label, all.wide_rate <= (OPEN_WALL_DEG if steep > 50.0 else OPEN_DEG), "%.2f of a degree" % all.wide_rate)
	if steep == 0.0:
		t.check("flat ground: the whole ball stays until 40 degrees", all.whole >= 1.0, "%.0f%%" % (all.whole * 100.0))
	rock.body.free()


# Knocked back, the ball rolls towards the camera and up to a wall.
func _rolled_to(steep: float, highest: float) -> void:
	var rock := Walk.valley(world, 40.0, steep, 2.0)
	await physics_frame
	await physics_frame
	var low := INF
	var high := 0.0
	var pace := 0.0
	var least := 1.0
	var note := ""
	for speed: float in [4.0, 8.0, 16.0]:
		for hz: int in RATES:
			for degrees: float in [-17.0, 0.0, 17.0]:
				var walk := _walk(rock.ground)
				var out := walk.roll(Vector3(2.0, 1.0, 0.0), Vector3(18.0, 1.0, 0.0), speed, Vector3.LEFT, deg_to_rad(degrees), hz)
				walk.rig.free()
				low = minf(low, out.low)
				high = maxf(high, out.high)
				least = minf(least, out.least)
				if out.pace > pace:
					pace = out.pace
					note = "%d m/s, %d Hz, %d up, %s" % [speed, hz, degrees, out.fast]
	var label := "%d degrees, the ball rolls to the wall" % steep
	t.check("%s: the lens stays over the ground" % label, low >= OVER_M, "lowest %.2f m" % low)
	t.check("%s: the lens is not thrown up the wall" % label, high <= highest, "%.1f m over the ball" % high)
	t.check("%s: half the ball stays in sight" % label, least >= 0.5, "%.0f%%" % (least * 100.0))
	t.check("%s: the picture never steps" % label, pace <= ROLL_PACE, "%.1f m/s, %s" % [pace, note])
	rock.body.free()


# At a sheer wall with the view away from it: the ball rests there, or touches it and rolls off.
func _at_wall() -> void:
	var rock := Walk.valley(world, 40.0, 84.0, 0.1)
	await physics_frame
	await physics_frame
	var least := 1.0
	var gone := 0.0
	var covers := -INF
	var note := ""
	for degrees: float in [-17.0, 0.0, 17.0]:
		for gap: float in [0.1, 0.5, 1.0, 1.5, 2.0, 4.0]:
			for bearing: float in [0.0, 30.0, 60.0, 90.0]:
				var walk := _walk(rock.ground)
				var at := Vector3(19.0 - gap, 1.0, 0.0)
				var out := walk.roll(at, at, 0.0, Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(bearing)), deg_to_rad(degrees), 60)
				walk.rig.free()
				least = minf(least, out.least)
				if out.covers > covers:
					covers = out.covers
					note = "%.1f m, %d up, %d aside" % [gap, degrees, bearing]
		for speed: float in [4.0, 8.0, 16.0]:
			var walk := _walk(rock.ground)
			gone = maxf(gone, walk.roll(Vector3(18.95, 1.0, 0.0), Vector3(2.0, 1.0, 0.0), speed, Vector3.LEFT, deg_to_rad(degrees), 60).lost_s)
			walk.rig.free()
	t.check("before a sheer wall the whole ball stays in sight", least >= 0.95, "%.0f%%" % (least * 100.0))
	t.check("before a sheer wall the ball leaves the crosshair free", covers <= COVERS_DEG, "%.1f degrees over it, %s" % [covers, note])
	t.check("half the ball is back soon after it leaves the wall", gone <= 0.3, "%.2f s" % gone)
	_along_wall(rock)
	rock.body.free()


# The ball rolls along the sheer wall while the view, away from it, swings to either side.
func _along_wall(rock: Dictionary) -> void:
	var flips := 0
	var pace := 0.0
	var hop := 0.0
	var note := ""
	for gap: float in [0.1, 0.3, 0.6, 1.0]:
		for degrees: float in [0.0, 17.0]:
			for swing: float in [15.0, 40.0]:
				for hz: int in [60, 120]:
					var walk := _walk(rock.ground)
					var from := Vector3(19.0 - gap, 1.0, -20.0)
					var out := walk.roll(from, from + Vector3.BACK * 40.0, 10.0, Vector3.LEFT, deg_to_rad(degrees), hz, deg_to_rad(swing))
					walk.rig.free()
					flips += out.flips
					hop = maxf(hop, out.hop)
					if out.pace > pace:
						pace = out.pace
						note = "%.1f m off, %d Hz, %d up, %s" % [gap, hz, degrees, out.fast]
	t.check("along a sheer wall: the lens never changes sides", flips == 0, "%d times" % flips)
	t.check("along a sheer wall: the lens never goes back and forth", hop <= HOP_M, "%.2f m" % hop)
	t.check("along a sheer wall: the picture never steps", pace <= PACE, "%.1f m/s, %s" % [pace, note])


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
	if REPORTED.has(row.map):
		_in_sight(row.map, REPORTED[row.map], height)
		_over_the_edge(row.map, REPORTED[row.map], height)
	_over_ground(row.map, all)
	ground.free()


# An ordinary look up on a falling road, with the ground climbing right behind the ball.
func _in_sight(label: String, drops: Array, height: Callable) -> void:
	var least := 1.0
	var note := ""
	for at: Vector2 in drops:
		for degrees: float in [0.0, 10.0, 17.0, 20.0]:
			for speed: float in [0.0, 14.0, 24.0]:
				var walk := _walk(height)
				if T.plant_active("--plant-high-ground"):
					walk.told_up = 0.9
				var out := Walk.tally()
				var ball := walk.rest_on(Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y))
				walk.pass_by(ball, Vector3.RIGHT, PI * 0.5, deg_to_rad(degrees), RATES[absi(int(at.y + degrees)) % 3], speed, out)
				walk.rig.free()
				if out.least < least:
					least = out.least
					note = "z %.0f, %.0f degrees up, %d m/s" % [at.y, degrees, speed]
	t.check("%s: most of the ball stays in sight up to 20 degrees up" % label, least >= 0.75, "%.0f%% at %s" % [least * 100.0, note])


# A ball that rolls over the edge of a drop leaves the ground there and lands farther down.
func _over_the_edge(label: String, drops: Array, height: Callable) -> void:
	var least := 1.0
	var note := ""
	for at: Vector2 in drops:
		for degrees: float in [10.0, 17.0, 20.0]:
			for speed: float in [8.0, 12.0, 16.0, 24.0]:
				var walk := _walk(height)
				walk.leaves = true
				walk.roll_s = 3.0
				walk.stays_over = T.plant_active("--plant-over-drop")
				var out := Walk.tally()
				var ball := walk.rest_on(Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y))
				walk.pass_by(ball, Vector3.RIGHT, PI * 0.5, deg_to_rad(degrees), RATES[absi(int(at.y + degrees + speed)) % 3], speed, out)
				walk.rig.free()
				print("EDGE %s z=%d up=%d speed=%d least=%.0f%% under half=%d of %d jump=%.2f %s" % [label, at.y, degrees, speed, out.least * 100.0, out.lost, out.frames, out.jump_m, out.worst])
				if out.least < least:
					least = out.least
					note = "z %.0f, %.0f degrees up, %d m/s" % [at.y, degrees, speed]
	# The view goes up and down again while the ball lies or rolls along under the edge.
	var pace := 0.0
	var lift := 0.0
	var steps := ""
	for at: Vector2 in drops:
		for down: float in [0.0, 6.0, 12.0]:
			for speed: float in [0.0, 14.0]:
				var walk := _walk(height)
				var z := at.y + down
				var ball := walk.rest_on(Vector3(at.x, float(height.call(at.x, z)) + 1.0, z))
				var out := walk.rise(ball, Vector3.BACK, PI, RATES[absi(int(z + speed)) % 3], speed)
				walk.rig.free()
				print("RISE %s z=%d speed=%d pace=%.1f lift=%.2f low=%.2f %s" % [label, z, speed, out.pace, out.height_rate, out.low, out.fast])
				if out.pace > pace:
					pace = out.pace
					steps = "z %.0f, %d m/s, %s" % [z, speed, out.fast]
				lift = maxf(lift, out.height_rate)
	t.check("%s, under the edge: the picture never steps" % label, pace <= PACE, "%.1f m/s at %s" % [pace, steps])
	t.check("%s, under the edge: the lens rises evenly" % label, lift <= SLOPE_LIFT_M, "%.2f m a degree" % lift)
	t.check("%s, over the edge and down: most of the ball stays in sight up to 20 degrees up" % label, least >= 0.75, "%.0f%% at %s" % [least * 100.0, note])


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
	walk.sinks = 0.5 if T.plant_active("--plant-low-lens") else 0.0
	walk.told_up = -INF if T.plant_active("--plant-no-ground") else 0.0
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
