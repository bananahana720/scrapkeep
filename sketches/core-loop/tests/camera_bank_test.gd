extends SceneTree
# guards: src/presentation/presentation.gd _cut_rock _exit_tree
# guards: src/world/park/cliff_skin.gd set_solid

# THE PLAYER NEVER SEES BLACK, NEVER SEES GREY GROUND ACROSS THE PICTURE, AND NEVER LOSES THE BALL.
# On a bank of about 30 degrees or more behind the ball, with the view up, the lens stands in the bank. Here: how it goes
# through the surface and back, that it does not tremble there, what stays in sight from within, and that the player
# does not see the world from outside.
# PLANT --plant-solid-ground -> [a 45 degree bank, view up at 45 degrees a second: ground across the picture for two pictures at most]
# PLANT --plant-blind -> [a 45 degree bank, view up at 45 degrees a second: the ball is lost for two pictures at most]
# PLANT --plant-forgets -> [a 45 degree bank: a view that shivers takes the lens through the ground once at most]
# PLANT --plant-drawn-within -> [a 45 degree bank: a machine beside the ball is in sight from within]
# PLANT --plant-open-sky -> [a sheer wall: no sky under the horizon]
# PLANT --plant-bare -> [a 45 degree bank: what shows through open ground is painted as stone]
# PLANT --plant-seen-through -> [the foot of the Dam's north bank: the land outside the park is never seen through the ground for longer than 0.2 s]
# PLANT --plant-low-edge -> [the foot of the Dam's north bank: straight down over the low edge the ground is missing for no longer than it was]
# PLANT --plant-dark-sky -> [the foot of the Dam's north bank: stone never covers sky or far land over the bank for longer than 0.1 s]
# PLANT --plant-flickers -> [the foot of the Dam's north bank: no spot of the picture turns to stone and back more than once a second]
# PLANT --plant-open-country -> [all that lies outside the park is stone behind a bank]
# PLANT --plant-told-higher -> [a rise lower than the lens stays whole under a level view]
# PLANT --plant-built-floor -> [off a kicker with the view 45 degrees up the ball is not lost]
# PLANT --plant-all-fade -> [only ground and rock go for a lens on its way through]
const T := preload("res://tests/support/t.gd")
const Walk := preload("res://tools/support/camera_walk.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const RATES := [60, 90, 120]
# Two pictures at 60 Hz.
const PASS_S := 0.034
# Ground over more than this much of the picture, nearer than the ball, is ground across the picture.
const ACROSS := 0.2
const HALF_BALL := 0.5
# The ball may roll out of a bank and into the next. Coming back sooner than this is trembling.
const RETURN_S := 0.5
# Less than half of the ball in sight, in one piece.
const LOST_S := 0.2
# So little of the picture nobody sees.
const ABROAD := 0.005
const DARK_S := 0.1
# The bank is even for so far each way. Then a rock wall begins, and up a wall the lens stands in rock.
const BANK_LONG_M := 21.0
# Slower balls are watched for so long. Later the lens looks over the bank's low edge at the real sky.
const BANK_LONG_S := 1.5
# One roll goes on over that edge. A strip of ground a few metres thick is missing there and the real sky shows, which is
# better than a dark lump in it. It took 0.27 to 0.30 s when this was written, and 0.35 s for a ball at 5 m/s. After it a wedge of up to this share of the
# picture may stay open at one side for as long as the whole ball is in sight.
const EDGE_ROLL := {"rolls": [[8.0, 60], [8.0, 90], [8.0, 120], [10.0, 60]], "long": 40.0, "way": PI, "turn": 45.0, "lasts": 0.3}
const WEDGE := 0.025
const WHOLE := 0.95
const GRAVITY := 26.0
# Rays far longer than any park is wide.
const REACH := 900.0
# The sky under the horizon the lens sees where the ball sees ground, in hundredths of the picture.
const OPEN := 3.0
# From here on down, as the ray's y, the sky is painted as stone while the lens is in the rock: time_sky.gdshader.
const PAINTED := 0.03
const FADES := ["res://assets/park/cliff_lens.gdshaderinc", "res://src/world/park/park_terrain.gd"]
# What stands outside the park, and the sky. Behind a bank all of it is stone.
const WITHIN := "res://assets/shaders/bank_within.gdshaderinc"
const COUNTRY := {"res://assets/shaders": "far_", "res://src/presentation": "time_sky"}
# The parks change, so a bank is looked for: degrees steep, from 3 m before the ball to 12 behind it.
const BANKS := {"park_dam": {"the Dam's 30 degree bank": 30.0}}
# On the foot of a bank the lens is wanted in the ground and out of it by turns.
const FEET := {"park_dam": {"the foot of the Dam's north bank": Vector2(-162, 242)}}
# Few parks have one as steep and even as this, so it is made up.
const MADE_UP := "a 45 degree bank"
const DROPS := {"park_pit": {"the Pit's first drop": Vector2(0, -272), "the Pit's third drop": Vector2(0, -101)}}


# A planted fault: a steep bank lets the lens in without a look at how the ball stands from over it.
class Careless extends "res://src/movement/chase_camera.gd":
	func _fits_over(_ball: Vector3, _desired: Vector3, _floor_at: Callable) -> bool:
		return false


# The walk, with what is on the screen picture by picture.
class Look extends "res://tools/support/camera_walk.gd":
	# Degrees up, the share of the picture that is ground before the ball, the share of the ball in sight.
	var rows: Array = []
	var solid := false
	var blind := false
	# A planted fault: nobody hears of the cut.
	var deaf := false
	# What the shader does with the sky and the far land, by its own numbers. Empty: it is not looked at.
	var stone := {}
	# Planted faults: no stone, the lens on top of the bank is not asked, and the stone comes and goes.
	var no_stone := false
	# Four times as many rays, and a wedge may stay open.
	var fine := false
	var no_top := false
	var flickers := false
	var _spots := PackedInt32Array()
	var _turned := {}
	var _painted := false
	var _cut := 0.0
	var _look := PhysicsRayQueryParameters3D.new()

	func careless(parent: Node3D) -> void:
		rig.free()
		rig = Careless.new()
		parent.add_child(rig)
		rig.set_process(false)
		rig.setup(_ball, Tuning.new())
		rig.cam.make_current()

	func _over(eye: Vector3) -> float:
		var cam := rig.cam
		var half := tan(deg_to_rad(cam.fov) * 0.5)
		var ball := cam.global_basis.inverse() * (_ball.at - eye)
		var mid := ball.y / -ball.z / half
		var near := 0
		_look.hit_back_faces = false
		for j in 12:
			for i in 20:
				var up := 1.0 - (j + 0.5) / 6.0
				if up < mid:
					continue
				_look.from = eye
				_look.to = eye + cam.global_basis * Vector3(((i + 0.5) / 10.0 - 1.0) * half * ASPECT, up * half, -1.0) * -ball.z * 0.9
				near += int(not space.intersect_ray(_look).is_empty())
		var gone := 0.0 if solid else rig.passes_ground()
		rows.append([rad_to_deg(rig.pitch), near / 240.0 * (1.0 - gone), 0.0 if blind and gone > 0.0 else lerpf(_share(eye, half), _framed(eye, half), gone)])
		return super(eye)

	# x: the share of the picture where a lens on top of the ground would see ground, and this one sees out of the park.
	# y: the share where that lens would see sky or far land too, and this one sees stone over the horizon.
	func _abroad(eye: Vector3, tick: int, hz: int) -> Vector2:
		if _cut <= 0.0:
			_spots.fill(-1)
			return Vector2.ZERO
		var top := Vector3(eye.x, maxf(eye.y, float(floor_at.call(eye.x, eye.z)) + rig.CAM_FLOOR_CLEARANCE), eye.z)
		var half := tan(deg_to_rad(rig.cam.fov) * 0.5)
		var holds := 0.0 if no_stone else rig.stone_behind() * _cut * (float(tick / (hz / 12) % 2) if flickers else 1.0)
		var out := Vector2.ZERO
		var many := 2 if fine else 1
		_spots.resize(240 * many * many)
		_look.hit_back_faces = false
		for j in 12 * many:
			for i in 20 * many:
				var way := (rig.cam.global_basis * Vector3(((i + 0.5) / 10.0 / many - 1.0) * half * ASPECT, (1.0 - (j + 0.5) / 6.0 / many) * half, -1.0)).normalized()
				_look.from = eye
				_look.to = eye + way * REACH
				if not space.intersect_ray(_look).is_empty():
					_spots[j * 20 * many + i] = -1
					continue
				_look.from = top
				_look.to = top + way * REACH
				var dark := maxf(_cut * smoothstep(0.0, PAINTED, -way.y), holds * _within(eye, top, way) if holds > 0.0 else 0.0)
				if not space.intersect_ray(_look).is_empty():
					out.x += 1.0 - dark
				elif way.y > 0.0:
					out.y += dark
				_turns(j * 20 * many + i, dark, float(tick) / hz)
		return out / float(_spots.size())

	# The same sum as bank_within() in the shader.
	func _within(eye: Vector3, top: Vector3, way: Vector3) -> float:
		var over := -INF
		for k in range(1, int(stone["WITHIN_STEPS"]) + 1):
			over = maxf(over, _over_ground(eye + way * (stone["WITHIN_M"] / stone["WITHIN_STEPS"] * k)))
			if over >= 0.0:
				return 0.0
		var clear := INF
		var far: float = stone["TOP_FIRST_M"]
		for k in int(stone["TOP_STEPS"]):
			if clear <= 0.0 or no_top:
				break
			clear = minf(clear, _over_ground(top + way * far))
			far = far * stone["TOP_GROWS"] + stone["TOP_ADDS_M"]
		return smoothstep(0.0, stone["WITHIN_EDGE_M"], -over) * (1.0 if no_top else 1.0 - smoothstep(0.0, stone["TOP_EDGE_M"], clear))

	# The shader has the heights every 2 m and draws straight lines between them.
	func _over_ground(at: Vector3) -> float:
		var x := floorf(at.x * 0.5) * 2.0
		var z := floorf(at.z * 0.5) * 2.0
		var share := (at.x - x) * 0.5
		var near := lerpf(floor_at.call(x, z), floor_at.call(x + 2.0, z), share)
		return at.y - lerpf(near, lerpf(floor_at.call(x, z + 2.0), floor_at.call(x + 2.0, z + 2.0), share), (at.z - z) * 0.5)

	# Counts how often a spot turned to stone or back within the last second.
	func _turns(spot: int, dark: float, now: float) -> void:
		var was := _spots[spot]
		_spots[spot] = 1 if dark > 0.6 else (0 if dark < 0.4 else was)
		if was < 0 or _spots[spot] == was:
			return
		var list: Array = _turned.get_or_add(spot, [])
		list.append(now)
		while now - float(list[0]) > 1.0:
			list.pop_front()

	func _most_turns() -> int:
		return _turned.values().reduce(func(most: int, list: Array) -> int: return maxi(most, list.size()), 0)

	# As _share, where nothing stands before the ball.
	func _framed(eye: Vector3, half: float) -> float:
		var axes := rig.cam.global_basis
		var framed := 0
		for k in SPOTS:
			var out := 0.92 * sqrt((k + 0.5) / SPOTS)
			var local := axes.inverse() * (_ball.at + (axes.x * cos(TAU * 0.618034 * k) + axes.y * sin(TAU * 0.618034 * k)) * out - eye)
			framed += int(local.z < -0.05 and absf(local.y) < -local.z * half and absf(local.x) < -local.z * half * ASPECT)
		return float(framed) / SPOTS


	# The ball rests or rolls while `turn` turns the view. Answers how often the lens goes through the ground, how often it
	# is back within RETURN_S, and how high it stands at the end.
	func hold(at: Vector3, way: Vector3, speed: float, lasts: float, look: Vector3, degrees: float, hz: int, turn := Callable()) -> Dictionary:
		var out := {"through": 0, "back": 0, "bare": 0, "fickle": 0, "abroad": 0.0, "dark": 0.0, "turns": 0, "wedge": 0.0}
		var abroad := Vector2.ZERO
		var step := 1.0 / hz
		_ball.at = rest_on(at)
		_ball.state.velocity = way * speed
		_ball.state.grounded = true
		rig.snap(look, deg_to_rad(degrees))
		var physics := 1.0
		var shown := Vector3.INF
		var within := false
		var since := INF
		var wants := false
		var decided := INF
		for tick in int((0.5 + lasts) * hz):
			var now := maxf(tick * step - 0.5, 0.0)
			var spot := at + way * speed * now
			_ball.at = _on_ground(spot, float(floor_at.call(spot.x, spot.z)) + 1.0)
			if turn.is_valid():
				turn.call(rig, now)
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			if no_ease:
				rig.forget_lens()
			rig._process(step)
			_painted = false
			_cut = 0.0
			rig.frame_pod(_told, _on_cut, shown)
			out.bare += int(rig.passes_ground() > 0.0 and not _painted)
			var eye := rig.cam.global_position
			shown = eye - _ball.at
			since += step
			decided += step
			if rig.wants_bank() != wants and now > 0.0:
				out.fickle += int(decided < RETURN_S - step)
				decided = 0.0
			wants = rig.wants_bank()
			var over := eye.y - float(floor_at.call(eye.x, eye.z))
			# In when it is well in and out when it is well out: a lens along the surface is neither.
			var now_in := over < -0.3 if not within else over < 0.2
			if now_in != within and now > 0.0:
				out.through += 1
				out.back += int(since < RETURN_S)
				since = 0.0
			within = now_in
			if not stone.is_empty() and now > 0.0:
				var share := _abroad(eye, tick, hz)
				var bare := share.x > ABROAD
				if fine and share.x <= WEDGE:
					bare = bare and _share(eye, tan(deg_to_rad(rig.cam.fov) * 0.5)) < WHOLE
					out.wedge = maxf(out.wedge, share.x)
				abroad.x = abroad.x + step if bare else 0.0
				abroad.y = abroad.y + step if share.y > ABROAD else 0.0
				out.abroad = maxf(out.abroad, abroad.x)
				out.dark = maxf(out.dark, abroad.y)
				out.turns = maxi(out.turns, _most_turns())
		return out

	# The ball rolls from x -6 over the edge at 0 and falls. Answers how long less than half of it is in sight.
	func fly(ground: Callable, way: Vector3, speed: float, degrees: float, hz: int) -> float:
		var step := 1.0 / hz
		var x := -6.0
		var falls := 0.0
		var high := float(ground.call(x, 0.0)) + Tuning.RADIUS
		var physics := 1.0
		var shown := Vector3.INF
		var run := 0.0
		var longest := 0.0
		rig.snap(way, deg_to_rad(degrees))
		for tick in int(2.0 * hz):
			var rolls := tick * step > 0.5
			if rolls:
				x += speed * step
				falls += GRAVITY * step
				high = maxf(high - falls * step, float(ground.call(x, 0.0)) + Tuning.RADIUS)
				if high - float(ground.call(x, 0.0)) <= Tuning.RADIUS + 0.001:
					falls = 0.0
			_ball.at = way * x + Vector3.UP * high
			_ball.state.velocity = way * speed * float(rolls) + Vector3.DOWN * falls
			_ball.state.grounded = falls < 1.0
			physics += step * PHYSICS_HZ
			if physics >= 1.0:
				physics = fmod(physics, 1.0)
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			shown = rig.cam.global_position - _ball.at
			run = run + step if rolls and ball_share(tan(deg_to_rad(rig.cam.fov) * 0.5)) < 0.5 else 0.0
			longest = maxf(longest, run)
		return longest

	func _on_cut(eye: Vector3, at: Vector3, depth: float) -> void:
		super(eye, at, depth)
		_painted = depth > -0.05 and not deaf
		_cut = smoothstep(-0.3, -0.05, depth)

	func ball_share(half: float) -> float:
		return _share(rig.cam.global_position, half)

	func cut_share() -> float:
		var over: float = rig.cam.global_position.y - float(floor_at.call(rig.cam.global_position.x, rig.cam.global_position.z))
		return smoothstep(-0.3, -0.05, -over) if _opened else 0.0


var t := T.new("camera_bank_test")
var world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	_only_ground_goes()
	_country_is_stone()
	var rock := Walk.valley(world, 30.0, 45.0, 2.0)
	await physics_frame
	await physics_frame
	var foot := Walk.beside(rock.ground, 30.0, 4.0)
	_through(MADE_UP, foot, Vector3.RIGHT, rock.ground)
	_still(MADE_UP, foot, Vector3.RIGHT, rock.ground)
	_within(MADE_UP, foot, Vector3.RIGHT, rock.ground)
	rock.body.free()
	await _low_rise()
	await _kicker()
	var wall := Walk.valley(world, 30.0, 84.0, 2.0)
	await physics_frame
	await physics_frame
	var open := _open_along(Walk.beside(wall.ground, 30.0), Vector3.RIGHT, wall.ground, [-15.0, 0.0, 15.0])
	t.check("a sheer wall: no sky under the horizon", open <= OPEN, "%.1f hundredths of the picture" % open)
	wall.body.free()
	var drawn := ParkTerrain.draw_regions
	ParkTerrain.draw_regions = false
	for row: Dictionary in ParkDefs.DEFS:
		if not (BANKS.has(row.map) or DROPS.has(row.map)):
			continue
		var ground := ParkTerrain.new()
		root.add_child(ground)
		ground.start(row.map, Terrain.map_named(row.map, row.stage), false)
		await physics_frame
		await physics_frame
		var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
		for label: String in BANKS.get(row.map, {}):
			var up := Vector3.ZERO
			var ball := _bank(BANKS[row.map][label], height)
			if t.check("%s is found" % label, ball.is_finite()):
				up = _uphill(ball, height)
				print("BANK %s at %s" % [label, ball])
				_through(label, ball, up, height)
				_still(label, ball, up, height)
				_within(label, ball, up, height)
		for label: String in FEET.get(row.map, {}):
			var at: Vector2 = FEET[row.map][label]
			_holds(label, Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y), height)
			_looks_home(label, Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y), height)
		for label: String in DROPS.get(row.map, {}):
			var at: Vector2 = DROPS[row.map][label]
			var ball := Vector3(at.x, float(height.call(at.x, at.y)) + 1.0, at.y)
			_through(label, ball, Vector3.FORWARD, height)
			_still(label, ball, Vector3.FORWARD, height)
			_within(label, ball, Vector3.FORWARD, height)
		ground.free()
	ParkTerrain.draw_regions = drawn
	quit(t.verdict())


func _uphill(at: Vector3, height: Callable) -> Vector3:
	return Vector3(height.call(at.x + 2.0, at.z) - height.call(at.x - 2.0, at.z), 0, height.call(at.x, at.z + 2.0) - height.call(at.x, at.z - 2.0)).normalized()


# The first place in the park where the ground climbs evenly at `steep` degrees.
func _bank(steep: float, height: Callable) -> Vector3:
	for z in range(-690, 700, 5):
		for x in range(-690, 700, 5):
			var at := Vector3(x, float(height.call(x, z)) + 1.0, z)
			var up := _uphill(at, height)
			if up == Vector3.ZERO:
				continue
			var even := true
			var last := float(height.call(x - up.x * 3.0, z - up.z * 3.0))
			for far: float in [0.0, 3.0, 6.0, 9.0, 12.0]:
				var here := float(height.call(x + up.x * far, z + up.z * far))
				even = even and absf(rad_to_deg(atan((here - last) / 3.0)) - steep) < 5.0
				last = here
				if not even:
					break
			if even:
				return at
	return Vector3.INF


func _look(height: Callable) -> Look:
	var walk := Look.new(world, height)
	walk.solid = T.plant_active("--plant-solid-ground")
	walk.blind = T.plant_active("--plant-blind")
	walk.no_ease = T.plant_active("--plant-forgets")
	walk.deaf = T.plant_active("--plant-bare")
	return walk


# The view goes from 15 degrees down to 35 up and back, slowly, as a player looks up, and fast.
func _through(label: String, ball: Vector3, up: Vector3, height: Callable) -> void:
	for pace: float in [15.0, 45.0, 120.0]:
		var worst := {"up": Vector2.ZERO, "down": Vector2.ZERO}
		for hz: int in (RATES if pace == 45.0 else [60]):
			var walk := _look(height)
			walk.rise(walk.rest_on(ball), up, 0.0, hz, 0.0, -15.0, 35.0, pace)
			walk.rig.free()
			var top := 0
			for k in walk.rows.size():
				if walk.rows[k][0] > walk.rows[top][0]:
					top = k
			for leg: String in worst:
				var seconds := Vector2.ZERO
				for row: Array in (walk.rows.slice(0, top + 1) if leg == "up" else walk.rows.slice(top + 1)):
					seconds += Vector2(float(row[1] > ACROSS), float(row[2] < HALF_BALL)) / hz
				worst[leg] = (worst[leg] as Vector2).max(seconds)
		for leg: String in worst:
			var name := "%s, view %s at %d degrees a second" % [label, leg, pace]
			t.check("%s: ground across the picture for two pictures at most" % name, worst[leg].x <= PASS_S, "%.3f s" % worst[leg].x)
			t.check("%s: the ball is lost for two pictures at most" % name, worst[leg].y <= PASS_S, "%.3f s" % worst[leg].y)


func _land_of(ground: Callable) -> StaticBody3D:
	const CELLS := 65
	var map := HeightMapShape3D.new()
	var data := PackedFloat32Array()
	for z in CELLS:
		for x in CELLS:
			data.append(ground.call(float(x - CELLS / 2), 0.0))
	map.map_width = CELLS
	map.map_depth = CELLS
	map.map_data = data
	var part := CollisionShape3D.new()
	part.shape = map
	var body := StaticBody3D.new()
	body.add_child(part)
	world.add_child(body)
	await physics_frame
	await physics_frame
	return body


# The kicker of the Dam: twelve metres of ramp, then its lip and a drop of 2.8 m. The ball rolls over the lip and falls.
# For a while it is higher than the ramp the lens stands on, and yet the ramp is no floor that holds the lens up.
func _kicker() -> void:
	const RAMP := [[-14.0, -2.0], [-12.0, -1.8], [-9.0, -1.35], [0.0, 0.47], [2.0, -2.38], [30.0, -2.0]]
	var ground := func(x: float, _z: float) -> float:
		for i in range(1, RAMP.size()):
			if x < RAMP[i][0]:
				return lerpf(RAMP[i - 1][1], RAMP[i][1], clampf((x - RAMP[i - 1][0]) / (RAMP[i][0] - RAMP[i - 1][0]), 0.0, 1.0))
		return RAMP[-1][1]
	var body := await _land_of(ground)
	var told := (func(x: float, z: float) -> float: return float(ground.call(x, z)) - 0.3) if T.plant_active("--plant-built-floor") else ground
	for degrees: float in [15.0, 30.0, 45.0]:
		for hz: int in RATES:
			var walk := _look(told)
			var lost := walk.fly(ground, Vector3.RIGHT, 7.0, degrees, hz)
			t.check("off a kicker with the view %d degrees up the ball is not lost" % degrees, lost <= LOST_S, "%.2f s at %d Hz" % [lost, hz])
			walk.rig.free()
	body.free()


# A rise of 35 degrees that ends lower than the lens stands. The lens cannot stand in it and does not open it either.
func _low_rise() -> void:
	for high: float in [2.4, 2.7, 3.0]:
		var ground := func(x: float, _z: float) -> float: return clampf((x - 1.5) * 0.7, 0.0, high)
		var body := await _land_of(ground)
		var more := 0.6 if T.plant_active("--plant-told-higher") else 0.0
		var told := func(x: float, _z: float) -> float: return clampf((x - 1.5) * 0.7, 0.0, high + more)
		var walk := _look(told)
		if more > 0.0:
			walk.careless(world)
		walk.hold(Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 0.0, 1.5, Vector3.LEFT, 2.5, 60)
		var eye := walk.rig.cam.global_position
		var over := eye.y - float(ground.call(eye.x, eye.z))
		t.check("a rise lower than the lens stays whole under a level view", over > 0.0 and walk.rig.passes_ground() == 0.0, "%.1f m high, %.2f m over it, open %.2f" % [high, over, walk.rig.passes_ground()])
		walk.rig.free()
		body.free()


# A view once round goes in and out once. A view that shivers where the lens goes in, and a ball that rolls across the bank
# or down it, do not make it go to and fro.
func _holds(label: String, ball: Vector3, height: Callable) -> void:
	var up := _uphill(ball, height)
	var fickle := 0
	var note := ""
	for hz: int in RATES:
		for degrees: float in [20.0, 30.0]:
			for way: Vector3 in [up.cross(Vector3.UP), -up]:
				var walk := _look(height)
				var got := walk.hold(ball, way, 14.0, 3.0, -up, degrees, hz)
				if got.fickle > fickle:
					fickle = got.fickle
					note = "%s, %d up, %d Hz" % ["down" if way == -up else "across", degrees, hz]
				walk.rig.free()
	t.check("%s: the lens keeps its side for half a second" % label, fickle == 0, "%d changes too soon, %s" % [fickle, note])


# Ground is not drawn from below. Looking along its bank the lens would see the land outside the park through it.
func _looks_home(label: String, ball: Vector3, height: Callable) -> void:
	var up := _uphill(ball, height)
	var stone := {}
	for called: String in ["WITHIN_M", "WITHIN_STEPS", "WITHIN_EDGE_M", "TOP_STEPS", "TOP_FIRST_M", "TOP_GROWS", "TOP_ADDS_M", "TOP_EDGE_M"]:
		stone[called] = _number(WITHIN, called)
	var most := {"abroad": 0.0, "dark": 0.0, "turns": 0}
	var note := {"abroad": "", "dark": "", "turns": ""}
	for case: Array in [[60, 8.0], [60, 14.0], [90, 14.0], [120, 14.0], [60, 22.0]]:
		for turn: float in [-45.0, 45.0]:
			for k in 8:
				var walk := _look(height)
				walk.stone = stone
				walk.no_stone = T.plant_active("--plant-seen-through")
				walk.no_top = T.plant_active("--plant-dark-sky")
				walk.flickers = T.plant_active("--plant-flickers")
				var got := walk.hold(ball, Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8), case[1], minf(BANK_LONG_M / case[1], BANK_LONG_S), (-up).rotated(Vector3.UP, deg_to_rad(turn)), 30.0, case[0])
				for what: String in most:
					if got[what] > most[what]:
						most[what] = got[what]
						note[what] = "%d m/s at %d degrees, view %d, %d Hz" % [case[1], k * 45, turn, case[0]]
				walk.rig.free()
	t.check("%s: the land outside the park is never seen through the ground for longer than 0.2 s" % label, most.abroad <= LOST_S + 0.01, "%.2f s, %s" % [most.abroad, note.abroad])
	var edge := 0.0
	var edge_note := ""
	var wedge := 0.0
	for roll: Array in EDGE_ROLL.rolls:
		var walk := _look(height)
		walk.stone = stone
		walk.fine = true
		var speed: float = roll[0] * (0.5 if T.plant_active("--plant-low-edge") else 1.0)
		var got := walk.hold(ball, Vector3.FORWARD.rotated(Vector3.UP, EDGE_ROLL.way), speed, EDGE_ROLL.long / speed, (-up).rotated(Vector3.UP, deg_to_rad(EDGE_ROLL.turn)), 30.0, roll[1])
		if got.abroad > edge:
			edge = got.abroad
			edge_note = "%d m/s, %d Hz" % roll
		wedge = maxf(wedge, got.wedge)
		if got.turns > most.turns:
			most.turns = got.turns
			note.turns = "over the low edge, %d m/s, %d Hz" % roll
		walk.rig.free()
	t.check("%s: straight down over the low edge the ground is missing for no longer than it was" % label, edge <= EDGE_ROLL.lasts + 0.005, "%.2f s, %s; after it %.1f%% of the picture at most" % [edge, edge_note, wedge * 100.0])
	t.check("%s: stone never covers sky or far land over the bank for longer than 0.1 s" % label, most.dark <= DARK_S, "%.2f s, %s" % [most.dark, note.dark])
	t.check("%s: no spot of the picture turns to stone and back more than once a second" % label, most.turns <= 2, "%d turns, %s" % [most.turns, note.turns])


# A number the shader has too.
func _number(path: String, called: String) -> float:
	var code := FileAccess.get_file_as_string(path)
	var at := code.find(called + " = ")
	return code.substr(at + called.length() + 3).to_float() if at >= 0 else INF


# Whatever stands outside the park must know the bank, or it shows through.
func _country_is_stone() -> void:
	var bare := PackedStringArray()
	var knows := "bank_within(" if not T.plant_active("--plant-open-country") else "nobody_within("
	for folder: String in COUNTRY:
		for file: String in DirAccess.get_files_at(folder):
			# far_inside is the mist on a lens that is itself in the sea of cloud.
			if not file.begins_with(COUNTRY[folder]) or file.get_extension() != "gdshader" or file == "far_inside.gdshader":
				continue
			var code := FileAccess.get_file_as_string(folder.path_join(file))
			if not code.contains(WITHIN) or not (code.contains(knows) or code.contains(knows.replace("bank_within", "behind_bank"))):
				bare.append(file)
	t.check("all that lies outside the park is stone behind a bank", bare.is_empty(), ", ".join(bare))


func _still(label: String, ball: Vector3, up: Vector3, height: Callable) -> void:
	var round := 0
	var shivers := 0
	var back := 0
	var bare := 0
	var note := ""
	for hz: int in RATES:
		for degrees: float in [2.0, 20.0]:
			var walk := _look(height)
			var turns := func(rig: Walk.Chase, now: float) -> void: rig.yaw = atan2(up.x, up.z) + TAU * now / 6.0
			var once := walk.hold(ball, Vector3.ZERO, 0.0, 6.0, -up, degrees, hz, turns)
			round = maxi(round, once.through)
			bare += once.bare
			for case: Array in [["across", up.cross(Vector3.UP), 6.0], ["across", up.cross(Vector3.UP), 14.0], ["down", -up, 6.0], ["down", -up, 14.0]]:
				var got := walk.hold(ball, case[1], case[2], 2.0, -up, degrees, hz)
				bare += got.bare
				if got.back > back:
					back = got.back
					note = "%s at %d m/s, %d up, %d Hz" % [case[0], case[2], degrees, hz]
			walk.rig.free()
		for degrees: float in [-5.0, -3.0, -1.0, 1.0, 3.0, 5.0, 7.0]:
			var walk := _look(height)
			var shiver := func(rig: Walk.Chase, now: float) -> void: rig.pitch = deg_to_rad(degrees + 0.4 * sin(now * 25.0))
			shivers = maxi(shivers, walk.hold(ball, Vector3.ZERO, 0.0, 1.5, -up, degrees, hz, shiver).through)
			walk.rig.free()
	t.check("%s: a view once round takes the lens through the ground twice at most" % label, round <= 2, str(round))
	t.check("%s: a view that shivers takes the lens through the ground once at most" % label, shivers <= 1, str(shivers))
	t.check("%s: what shows through open ground is painted as stone" % label, bare == 0, "%d pictures" % bare)
	t.check("%s: a rolling ball does not bring the lens back at once" % label, back == 0, "%d times, %s" % [back, note])


# What a lens in the bank shows at rest.
func _within(label: String, ball: Vector3, up: Vector3, height: Callable) -> void:
	var hidden := 0
	var least := 1.0
	var side := up.cross(Vector3.UP)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.hit_back_faces = T.plant_active("--plant-drawn-within")
	for degrees: float in [15.0, 30.0]:
		var walk := _look(height)
		walk.hold(ball, Vector3.ZERO, 0.0, 1.0, -up, degrees, 60)
		var cam := walk.rig.cam
		var half := tan(deg_to_rad(cam.fov) * 0.5)
		var at := walk.rest_on(ball)
		least = minf(least, walk.ball_share(half))
		for spot: Vector3 in [side * 3.0, side * -3.0]:
			var machine := at + spot
			machine.y = float(height.call(machine.x, machine.z)) + 1.0
			ray.from = cam.global_position
			ray.to = machine
			hidden += int(not cam.is_position_in_frustum(machine) or not walk.space.intersect_ray(ray).is_empty())
		walk.rig.free()
	var open := _open_along(ball, up, height, [0.0, 15.0])
	t.check("%s: three quarters of the ball are in sight from within" % label, least >= 0.75, "%.0f%%" % (least * 100.0))
	t.check("%s: a machine beside the ball is in sight from within" % label, hidden == 0, "%d of 4 hidden" % hidden)
	t.check("%s: no sky under the horizon" % label, open <= OPEN, "%.1f hundredths of the picture" % open)


# The most of it for views straight out of the rock and along it, where the lens looks through the most of it.
func _open_along(ball: Vector3, up: Vector3, height: Callable, views: Array) -> float:
	var open := 0.0
	for turn: float in [-60.0, -30.0, 0.0, 30.0, 60.0]:
		for degrees: float in views:
			var walk := _look(height)
			walk.hold(ball, Vector3.ZERO, 0.0, 1.0, (-up).rotated(Vector3.UP, deg_to_rad(turn)), degrees, 60)
			open = maxf(open, _open(walk, walk.rest_on(ball), tan(deg_to_rad(walk.rig.cam.fov) * 0.5)))
			walk.rig.free()
	return open


# How many hundredths of the picture are sky under the horizon where the ball itself sees ground.
func _open(walk: Look, ball: Vector3, half: float) -> float:
	var cam := walk.rig.cam
	var cut := 0.0 if T.plant_active("--plant-open-sky") else walk.cut_share()
	var ray := PhysicsRayQueryParameters3D.new()
	ray.hit_back_faces = false
	var open := 0.0
	for j in 14:
		for i in 24:
			var way := (cam.global_basis * Vector3(((i + 0.5) / 12.0 - 1.0) * half * Walk.ASPECT, (1.0 - (j + 0.5) / 7.0) * half, -1.0)).normalized()
			if way.y >= 0.0:
				continue
			ray.from = cam.global_position
			ray.to = ray.from + way * REACH
			if not walk.space.intersect_ray(ray).is_empty():
				continue
			ray.from = ball
			ray.to = ball + way * (REACH - 20.0)
			open += 0.0 if walk.space.intersect_ray(ray).is_empty() else 1.0 - cut * smoothstep(0.0, PAINTED, -way.y)
	return open / 3.36


# Machines, warnings and things keep their own rules while the lens goes through the ground.
func _only_ground_goes() -> void:
	var others := PackedStringArray()
	var paths := ["res://assets/shaders/chase_clearance.gdshaderinc"] if not T.plant_active("--plant-all-fade") else [FADES[0]]
	for folder: String in ["res://assets/shaders", "res://src/combat", "res://src/boss", "res://src/world", "res://src/presentation"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() in ["gdshader", "gdshaderinc"]:
				paths.append(folder.path_join(file))
	for path: String in paths:
		if FileAccess.get_file_as_string(path).contains("chase_pass"):
			others.append(path.get_file())
	var both := FADES.all(func(path: String) -> bool: return FileAccess.get_file_as_string(path).contains("chase_pass"))
	t.check("only ground and rock go for a lens on its way through", others.is_empty() and both, ", ".join(others))
