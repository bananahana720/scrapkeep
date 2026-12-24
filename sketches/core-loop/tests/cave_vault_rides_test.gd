extends SceneTree
# smoke: fixed-fps=90

# A ball that rides up a wall of the Sinkhole stays under the drawn roof: above it the lens looks at the back of the rock.
# In every place the roof's row names as a climb, balls start 30 m before a wall with nobody at the stick, straight at it and
# at a slant. At 30 m/s none gets above the roof, at 48 m/s none for longer than a fifth of a second. And the drawn roof there
# ends inside the rock and not over it, so no gap opens between the two.
# What hangs from the roof starts just inside it, neither in the open air nor buried in the rock.
# Planted: the same rides and the same plants under a roof without climbs, and the roof's edge raised by 40 m.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FloraRows := preload("res://src/world/flora_rows.gd")
const Events := preload("res://src/core/game_events.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")

const PARK := "park_sinkhole"
const HZ := 90
const RUN_M := 30.0
const WATCH_S := 5.0
const LINES := 26
const SLANT_DEG := 55.0
const LONGEST_S := {30.0: 0.0, 48.0: 0.2}
# How far round a tube the roof's edge is looked at.
const TUBE_AROUND_M := 60.0
# Floor that is no wall yet, and rock that is one.
const FLAT_M := 3.0
const WALL_M := 24.0
# How deep in the roof a hanging plant may begin.
const HANG_IN_M := 2.0

var _t := T.new("cave_vault_rides_test")
var _world: Node3D
var _terrain
var _edges := {}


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
	var roof := _roof(row)
	var roofs := {"now": roof, "planted": _roof(low)}
	for index in (row["climbs"] as Array).size():
		var box: Rect2 = row["climbs"][index]["box"]
		var gaps := _gaps(roof, box.grow(CaveVault.CLIMB_EDGE_M))
		_t.check("climb %d: the roof ends inside the rock" % index, gaps[0].is_empty() and gaps[1] >= 40, "%d of %d places: %s" % [gaps[0].size(), gaps[1], gaps[0].slice(0, 8)])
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
	for place: Dictionary in row["tubes"]:
		var gaps := _gaps(roof, (place["box"] as Rect2).grow(TUBE_AROUND_M))
		_t.check("tubes in %s: the roof ends inside the rock" % place["box"], gaps[0].is_empty() and gaps[1] >= 40, "%d of %d places: %s" % [gaps[0].size(), gaps[1], gaps[0].slice(0, 8)])
	var loose := _loose(roof)
	_t.check("what hangs starts just inside the roof", loose[0].is_empty() and loose[1] > 0, "%d of %d: %s" % [loose[0].size(), loose[1], loose[0]])
	_t.check("planted, a roof without climbs: plants do not start in it", not _loose(roofs["planted"])[0].is_empty())
	var raised: Array = (_edges[roof] as Array).map(func(at: Vector3) -> Vector3: return at + Vector3.UP * 40.0)
	_edges["raised"] = raised
	var gone := _gaps("raised", row["climbs"][0]["box"])
	_t.check("planted, a roof higher than the rock leaves a gap", not gone[0].is_empty(), "%d of %d" % [gone[0].size(), gone[1]])
	quit(_t.verdict())


# On the bare ground, as the game builds it (DigScenery): Terrain.height() also counts the rock laid over a tube.
func _roof(row: Dictionary) -> CaveVault:
	var ground: Callable = _terrain.ground_callable(1)
	var vault := CaveVault.new(row, _terrain.map().park["park_rows"], func(at: Vector2) -> float: return (ground.call(at.x, at.y, 0.0) as Vector3).y)
	vault.start()
	var parent := Node3D.new()
	while vault.build_next(parent):
		pass
	_edges[vault] = _edge(parent)
	parent.free()
	return vault


# Places along the drawn roof's own edge where no rock stands over it, and how many were looked at. The rims of the holes do not count.
func _gaps(which: Variant, box: Rect2) -> Array:
	var open := []
	var looked := 0
	for at: Vector3 in _edges[which]:
		if not box.has_point(Vector2(at.x, at.z)):
			continue
		looked += 1
		if _terrain.height(at.x, at.z) < at.y:
			open.append([at.round(), roundf(_terrain.height(at.x, at.z))])
	return [open, looked]


# Hanging plants that start in the open under the roof or too deep in it, with how far over the roof, and how many hang.
func _loose(vault: CaveVault) -> Array:
	var loose := []
	var hanging := 0
	for stand: Array in JSON.parse_string(FileAccess.get_file_as_string(FloraRows.STANDS_FILE % PARK)):
		if stand.size() < 6:
			continue
		hanging += 1
		var over: float = _terrain.height(stand[1], stand[2]) + float(stand[5]) - vault.ceiling(stand[1], stand[2])
		if over < 0.0 or over > HANG_IN_M:
			loose.append([stand[1], stand[2], snappedf(over, 0.1)])
	return [loose, hanging]


# The middle of every side in the drawn roof that belongs to one triangle only.
func _edge(parent: Node3D) -> Array[Vector3]:
	var sides := {}
	for view: Node in parent.get_children():
		if not String(view.name).begins_with("Vault"):
			continue
		var arrays: Array = (view as MeshInstance3D).mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in order.size():
			var a := verts[order[k]]
			var b := verts[order[k + 1 if k % 3 < 2 else k - 2]]
			var side := [a, b] if a < b else [b, a]
			sides[side] = sides.get(side, 0) + 1
	var edge: Array[Vector3] = []
	for side: Array in sides:
		var at: Vector3 = (side[0] + side[1]) * 0.5
		var in_hole := func(hole: Dictionary) -> bool: return Vector2(at.x, at.z).distance_to(hole["at"]) < float(hole["r"]) * 1.4
		if sides[side] == 1 and not (CaveVault.PARKS[PARK]["holes"] as Array).any(in_hole):
			edge.append(at)
	return edge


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
