extends SceneTree
# smoke: fixed-fps=90

# A ball that rides up a wall of the Sinkhole stays under the drawn roof: above it the lens looks at the back of the rock.
# In every place the roof's row names as a climb, balls start 30 m before a wall with nobody at the stick, straight at it and
# at a slant. At 30 m/s none gets above the roof, at 48 m/s none for longer than a fifth of a second. And the roof there
# ends inside the rock and not over it, so no gap opens between the two.
# Planted: the same rides under a roof without climbs, and a roof higher than the rock.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")

const PARK := "park_sinkhole"
const HZ := 90
const RUN_M := 30.0
const WATCH_S := 5.0
const LINES := 26
const SLANT_DEG := 55.0
const LONGEST_S := {30.0: 0.0, 48.0: 0.2}
# Floor that is no wall yet, and rock that is one.
const FLAT_M := 3.0
const WALL_M := 24.0

var _t := T.new("cave_vault_rides_test")
var _world: Node3D
var _terrain


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	_terrain = Terrain.new({"DEFS": Parks.DEFS.filter(func(row: Dictionary) -> bool: return row["map"] == PARK)})
	_terrain.build(_world)
	_terrain.use(1)
	Engine.physics_ticks_per_second = HZ
	var row: Dictionary = CaveVault.PARKS[PARK]
	var low: Dictionary = row.duplicate()
	low.erase("climbs")
	var high: Dictionary = row.duplicate()
	high["climbs"] = (row["climbs"] as Array).map(func(place: Dictionary) -> Dictionary: return {"box": place["box"], "high": 80.0})
	var roof := _roof(row)
	var roofs := {"now": roof, "planted": _roof(low)}
	for index in (row["climbs"] as Array).size():
		var box: Rect2 = row["climbs"][index]["box"]
		var gaps := _gaps(roof, box)
		_t.check("climb %d: the roof ends inside the rock" % index, gaps[0].is_empty(), "%d of %d places: %s" % [gaps[0].size(), gaps[1], gaps[0].slice(0, 8)])
		var lines := _lines(box)
		_t.check("climb %d has walls to ride at" % index, lines.size() >= 8, "%d" % lines.size())
		for speed: float in LONGEST_S:
			var seen := await _ride(lines, speed, roofs)
			var over: Array = seen["now"].filter(func(ride: Array) -> bool: return ride[0] > LONGEST_S[speed] + 0.001)
			_t.check("climb %d at %d m/s: no ball is above the roof for longer than %.1f s" % [index, speed, LONGEST_S[speed]], over.is_empty(), "%d of %d: %s" % [over.size(), seen["now"].size(), over.slice(0, 6)])
			var planted: Array = seen["planted"].filter(func(ride: Array) -> bool: return ride[0] > LONGEST_S[speed] + 0.001)
			print("MEASURE climb %d at %d m/s: %d of %d balls above the roof too long, without climbs %d; highest %.0f m over the floor" % [index, speed, over.size(), seen["now"].size(), planted.size(), seen["top"]])
			if speed == 48.0:
				_t.check("planted, climb %d without its height: balls are above the roof" % index, planted.size() >= 2, "%d" % planted.size())
	var gone := _gaps(_roof(high), row["climbs"][0]["box"])
	_t.check("planted, a roof higher than the rock leaves a gap", not gone[0].is_empty(), "%d of %d" % [gone[0].size(), gone[1]])
	quit(_t.verdict())


func _roof(row: Dictionary) -> CaveVault:
	var vault := CaveVault.new(row, _terrain.map().park["park_rows"], func(at: Vector2) -> float: return _terrain.height(at.x, at.y))
	vault.start()
	var parent := Node3D.new()
	while vault.build_next(parent):
		pass
	parent.free()
	return vault


# Places where the roof has gone as far into a wall as it goes and the ground is still under it, and how many were looked at.
# The roof counts from where the rock stands WALL_M high, on cells of COARSE_M, so it may stop that much short of INTO_ROCK_M.
func _gaps(vault: CaveVault, box: Rect2) -> Array:
	var open := []
	var looked := 0
	for z in range(int(box.position.y) + 8, int(box.end.y), 16):
		for x in range(int(box.position.x) + 24, int(box.end.x), 16):
			var from := Vector2(x, z)
			if absf(_up(vault, from)) > FLAT_M:
				continue
			for turn in 8:
				var way := Vector2.from_angle(turn * TAU / 8.0)
				if _up(vault, from + way * 16.0) < WALL_M:
					continue
				looked += 1
				var foot := 0
				while _up(vault, from + way * foot) < WALL_M:
					foot += 1
				var met := false
				for m in range(foot, foot + int(CaveVault.INTO_ROCK_M - CaveVault.COARSE_M) + 1, 2):
					var at := from + way * m
					if not box.has_point(at) or _terrain.height(at.x, at.y) > vault.ceiling(at.x, at.y):
						met = true
						break
				if not met:
					open.append([from, way.round()])
	return [open, looked]


func _up(vault: CaveVault, at: Vector2) -> float:
	return _terrain.height(at.x, at.y) - vault.floor_at(at.y)


# Where a wall's foot is and the two ways a ball comes to it, spread evenly over the place.
func _lines(box: Rect2) -> Array:
	var flat := CaveVault.new(CaveVault.PARKS[PARK], [], Callable())
	var found := []
	for z in range(int(box.position.y), int(box.end.y), 10):
		for x in range(int(box.position.x), int(box.end.x), 10):
			for turn in 8:
				var way := Vector2.from_angle(turn * TAU / 8.0)
				var foot := _open(flat, Vector2(x, z), way, 44.0)
				if foot < RUN_M or foot > 43.0:
					continue
				var at := Vector2(x, z) + way * foot
				if _up(flat, at + way * 17.0) < WALL_M:
					continue
				for side: float in [SLANT_DEG, -SLANT_DEG]:
					var slant := way.rotated(deg_to_rad(side))
					if _open(flat, at - slant * RUN_M, slant, RUN_M) >= RUN_M - 6.0:
						found.append([at, way, slant])
						break
	var picked := []
	for k in mini(LINES, found.size()):
		picked.append(found[int(k * found.size() / float(mini(LINES, found.size())))])
	return picked


# How far a ball gets from a place before the floor ends in a wall or a hole.
func _open(vault: CaveVault, from: Vector2, way: Vector2, most: float) -> float:
	var m := 0.0
	while m < most:
		if absf(_up(vault, from + way * m)) > FLAT_M:
			return m
		m += 2.0
	return most


# For each roof the longest time every ball was above it, with where that was.
func _ride(lines: Array, speed: float, roofs: Dictionary) -> Dictionary:
	var balls := []
	for line: Array in lines:
		for way: Vector2 in [line[1], line[2]]:
			var at: Vector2 = line[0] - way * RUN_M
			var events := Events.new()
			_world.add_child(events)
			var ball := Player.new()
			_world.add_child(ball)
			var from: Vector3 = _terrain.drop_point(at.x, at.y, Tuning.RADIUS)
			ball.setup(Tuning.new(), events, from)
			ball.source = Intent.Scripted.new()
			ball.set_process(false)
			ball.reset_to(from, Vector3(way.x, 0.0, way.y) * speed)
			ball.body().collision_layer = 0
			balls.append({"ball": ball, "events": events, "run": {}, "most": {}, "where": {}})
	var out := {"top": 0.0}
	for tick in int(WATCH_S * HZ):
		await physics_frame
		for ride: Dictionary in balls:
			var at: Vector3 = ride["ball"].ball_position()
			for kind: String in roofs:
				var vault: CaveVault = roofs[kind]
				out["top"] = maxf(out["top"], at.y - vault.floor_at(at.z))
				var over: bool = is_finite(vault.roof_at(at.x, at.z)) and at.y > vault.ceiling(at.x, at.z)
				ride["run"][kind] = ride["run"].get(kind, 0) + 1 if over else 0
				if ride["run"][kind] > ride["most"].get(kind, 0):
					ride["most"][kind] = ride["run"][kind]
					ride["where"][kind] = at.round()
	for kind: String in roofs:
		out[kind] = balls.map(func(ride: Dictionary) -> Array: return [ride["most"].get(kind, 0) / float(HZ), ride["where"].get(kind, Vector3.ZERO)])
	for ride: Dictionary in balls:
		ride["ball"].queue_free()
		ride["events"].queue_free()
	await physics_frame
	return out
