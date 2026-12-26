extends SceneTree

# Every park cracked_cache opens onto ground a ball can reach, and no cliff shuts a ball in it:
#   face  the ground out from its open face rises no more than RISE_M within NEAR_M, so a cliff never
#         stands across its mouth (a long slope up the run-up is fine).
#   ledge where the ground behind its walls rises more than RISE_M within BACK_M, a ball can roll off that ledge onto
#         the room. A room in a housing then has a roof that a ball lands on, wherever over the room it comes down.
#         An open room lets the ball in and sinks its front for it, so it rolls out again (cache_way_out_test).
#         A shutter without a hut has no walls beside or behind it, so a ball that lands there rolls away.
#
# Secret spots (secrets.gd FINDS, DOOR and ROOMS, pilot_story.gd PATCH_TRAIL) are checked spot by spot from
# the tables, not only the ones this run drew, and on top of the two checks above:
#   mouth the ground out to RUN_M in front of the face never lies more than CLIMB_M below the room's
#         floor, so a ball rolled at the face neither falls into a slot on the way nor climbs to it. A room that lies
#         higher has to be broken by a real ball that starts from rest RUN_UP_M away and boosts once.
#
# Planted, on drawn ground so that no change of a park takes the fault away: a cliff across the mouth, one behind the
# back wall, a crest beside one side wall, a slot in the run-up and a ramp up to the face.
# PLANT --plant-no-roof -> [under a roof]
# PLANT --plant-shut-gate -> [lets a ball out]
# PLANT --plant-walled -> [holds no ball behind its shutter]
# PLANT --plant-no-boost -> [is broken from below]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")

const Tuning := preload("res://src/movement/tuning.gd")
const Augments := preload("res://src/movement/augments.gd")

const NEAR_M := 8.0
const RISE_M := 4.0
const BACK_M := 20.0
const RUN_M := 16.0
const CLIMB_M := 2.0
const RUN_UP_M := 20.0
const BREAK_S := 4.0
# A roof lies at least this far over the floor of its room.
const ROOF_M := 4.0
const OVER_M := 16.0
# Out from behind a shutter, over the unevenness of the ground.
const OUT_M := 12.0
const CLEAR_M := 1.0

var _t := T.new("park_cache_faces_test")
# Housings that stand under a ledge somewhere, and those a ball was let down on.
var _need_roof := {}
var _roofed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_planted()
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	# A wire's room stands once the player knows of it.
	for id: String in PilotStory.PATCH_TRAIL:
		game.ctx.codex.mark_known(id)
	var caches := 0
	var spots := 0
	for i in game.ctx.terrain.maps.size():
		var m = game.ctx.terrain.maps[i]
		if not "park" in m:
			continue
		var map_id := String(m.park.get("map", ""))
		game.flow.enter_stage(i + 1, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		var ground := func(x: float, z: float) -> float: return game.ctx.terrain.height(x, z)
		for s in game.world.activities.sites.duplicate():
			# The park's own cracked_cache rows and the field finds; other caches draw their spots per run.
			if not is_instance_valid(s) or s.id != "cracked_cache" or not (s.has_meta("find") or _authored(m, s)):
				continue
			caches += 1
			var face: Vector2 = s.rule["face"]
			var at := Vector2(s.global_position.x, s.global_position.z)
			var rise := _rise(ground, at, face)
			_t.check("%s %s opens onto reachable ground" % [map_id, s.name], rise <= RISE_M,
				"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
			if s.rule.get("housing", "") != "":
				_lands_on_roof(game, "%s %s" % [map_id, s.name], s)
			elif s.has_meta("front_state"):
				_stands_open(game, "%s %s" % [map_id, s.name], s)
			else:
				await _lets_out(game, "%s %s" % [map_id, s.name], s)
		spots += await _secret_spots(game, ground, map_id)
	for housing: String in _need_roof:
		_t.check("%s, which stands under a ledge, is under a roof" % housing, _roofed.has(housing), str(_need_roof[housing]))
	_t.check("park caches found", caches >= 8, "%d" % caches)
	var want := Secrets.ROOMS.size() + 1
	for id in Secrets.FINDS:
		want += (Secrets.FINDS[id]["spots"] as Array).size()
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for map_id in node.get("spots", {}):
			want += (node["spots"][map_id] as Array).size()
	_t.eq("every secret spot checked", spots, want)
	quit(_t.verdict())


# Drawn ground around a room at (0, 0) that faces +z. Level ground comes first: it has none of the faults.
func _planted() -> void:
	var here := Vector2.ZERO
	var face := Vector2(0.0, 1.0)
	var level := func(_x: float, _z: float) -> float: return 0.0
	_t.eq("level ground has no fault", [_rise(level, here, face), _back_rise(level, here, face, true), _drop(level, here, face)], [0.0, 0.0, 0.0])
	var across := _rise(func(_x: float, z: float) -> float: return 15.0 if z > 4.0 else 0.0, here, face)
	_t.check("planted: a cliff across the mouth fails", across > RISE_M, "%.1f m" % across)
	var behind := _back_rise(func(_x: float, z: float) -> float: return 15.0 if z < -14.0 else 0.0, here, face)
	_t.check("planted: a cliff behind the back wall is found", behind > RISE_M, "%.1f m" % behind)
	var crest := func(x: float, _z: float) -> float: return 20.0 if x > 5.0 else 0.0
	_t.check("planted: a crest beside one side wall is found from that side only",
		_back_rise(crest, here, face, true) > RISE_M and _back_rise(crest, here, face) <= RISE_M)
	var slot := _drop(func(_x: float, z: float) -> float: return -20.0 if z > 9.0 and z < 14.0 else 0.0, here, face)
	_t.check("planted: a slot in the run-up fails the mouth check", slot > CLIMB_M, "%.1f m" % slot)
	var ramp := _drop(func(_x: float, z: float) -> float: return -0.33 * maxf(z, 0.0), here, face)
	_t.check("planted: a ramp up to the face fails the mouth check", ramp > CLIMB_M, "%.1f m" % ramp)


# Lets a body of the ball's size down over nine places of the room.
func _lands_on_roof(game, label: String, s) -> void:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = Tuning.RADIUS
	query.collision_mask = Augments.WORLD_MASK
	query.motion = Vector3.DOWN * OVER_M
	var lowest := INF
	for x in [-0.6, 0.0, 0.6]:
		for z in [0.2, 0.5, 0.8]:
			query.transform.origin = s.to_global(Vector3(x * Activities.WALL_HALF_W, OVER_M, -z * Activities.WALL_DEPTH))
			lowest = minf(lowest, OVER_M * (1.0 - space.cast_motion(query)[0]))
	if T.plant_active("--plant-no-roof"):
		lowest = 0.0
	if _t.check("%s is under a roof" % label, lowest >= ROOF_M, "a ball stops %.1f m over its floor" % lowest):
		_roofed[String(s.rule.get("housing", ""))] = true


# A ball that lies in an open room sinks the front.
func _lets_out(game, label: String, s) -> void:
	if not T.plant_active("--plant-shut-gate"):
		game.player.reset_to(s.to_global(Vector3(0.0, Tuning.RADIUS + 0.05, -Activities.WALL_DEPTH * 0.5)))
	for i in 10:
		await physics_frame
	_t.check("%s lets a ball out" % label, s.wall.collision_layer == 0)


# A shutter without a hut stands alone: no wall behind it holds a ball that came down there. One side is enough.
func _stands_open(game, label: String, s) -> void:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = Tuning.RADIUS
	query.collision_mask = Augments.WORLD_MASK
	query.transform.origin = s.to_global(Vector3(0.0, Tuning.RADIUS + CLEAR_M, -Activities.WALL_DEPTH * 0.5))
	var free := []
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]:
		query.motion = s.global_basis * way * OUT_M + Vector3.UP * CLEAR_M
		if space.cast_motion(query)[0] >= 1.0 and not T.plant_active("--plant-walled"):
			free.append(way)
	_t.check("%s holds no ball behind its shutter" % label, not free.is_empty(), str(free))


func _breaks(game, label: String, s, below: String) -> void:
	var from: Vector3 = s.to_global(Vector3(0.0, 0.0, RUN_UP_M))
	from.y = game.ctx.terrain.height(from.x, from.z) + Tuning.RADIUS + 0.05
	var way: Vector3 = -s.global_basis.z
	game.player.reset_to(from)
	var rate := Engine.physics_ticks_per_second
	for i in int(BREAK_S * rate):
		var yaw: float = game.camera.yaw
		game.player.source.hold = {"move": Vector2(way.dot(Vector3(cos(yaw), 0.0, -sin(yaw))), way.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))), "shift_held": true}
		if i == rate / 2 and not T.plant_active("--plant-no-boost"):
			game.player.source.press = {"boost_pressed": true}
		await physics_frame
		if s.done:
			break
	game.player.source.hold = {}
	_t.check("%s is broken from below" % label, s.done, below)


func _rise(ground: Callable, at: Vector2, face: Vector2) -> float:
	var y0: float = ground.call(at.x, at.y)
	var top := -INF
	for d in [2.0, 4.0, 6.0, NEAR_M]:
		var p: Vector2 = at + face * d
		top = maxf(top, ground.call(p.x, p.y) - y0)
	return top


# The rise behind the back wall, from the room's floor at its face: on the centreline, and with
# `sides` behind both side walls too (a ridge running past one side drops a ball onto that wall as
# surely as one behind; the radio's first slot_fin_far draft stood 6 m off the fin's 20 m crest).
func _back_rise(ground: Callable, at: Vector2, face: Vector2, sides := false) -> float:
	var y0: float = ground.call(at.x, at.y)
	var wall := at - face * (Activities.WALL_DEPTH + 0.5)
	var side := Vector2(-face.y, face.x)
	var top := -INF
	for lane in ([-Activities.WALL_HALF_W, 0.0, Activities.WALL_HALF_W] if sides else [0.0]):
		for d in [0.0, 4.0, 8.0, 12.0, 16.0, BACK_M]:
			var p: Vector2 = wall - face * d + side * lane
			top = maxf(top, ground.call(p.x, p.y) - y0)
	return top


# Every secret spot on this park from the tables: each find's spots, the timed door and the first-win
# rooms (a room has no face of its own, so it takes the cache rule's).
func _secret_spots(game, ground: Callable, map_id: String) -> int:
	var rows := []
	for id in Secrets.FINDS:
		var f: Dictionary = Secrets.FINDS[id]
		if f["map"] == map_id:
			for spot in f["spots"]:
				rows.append({"name": "%s at %s" % [id, spot["site"]], "at": spot["at"], "face": spot["face"], "housing": spot.get("housing", f.get("housing", ""))})
	for node: Dictionary in PilotStory.PATCH_TRAIL.values():
		for spot in node.get("spots", {}).get(map_id, []):
			rows.append({"name": "%s at %s" % [node["id"], spot["site"]], "at": spot["at"], "face": spot["face"], "housing": spot.get("housing", node.get("housing", ""))})
	if Secrets.DOOR["map"] == map_id:
		rows.append({"name": "timed door", "at": Secrets.DOOR["at"], "face": Secrets.DOOR["face"], "housing": Secrets.DOOR.get("housing", "")})
	var rule_face: Vector2 = Activities.RULES["cracked_cache"]["face"]
	# The first-win rooms keep the centreline back check: the islands' highdraft_lookout has 5-9 m rock
	# teeth beside its west wall (7.4 m on that lane, 26 Oct), a world 3 look owed after world 1.
	for id in Secrets.ROOMS:
		if Secrets.ROOMS[id]["map"] == map_id:
			rows.append({"name": id, "at": Secrets.ROOMS[id]["at"], "face": [rule_face.x, rule_face.y], "room": true})
	for row in rows:
		var at := _front(row)
		var face := _face(row)
		var rise := _rise(ground, at, face)
		_t.check("%s %s opens onto reachable ground" % [map_id, row["name"]], rise <= RISE_M,
			"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
		var back := _back_rise(ground, at, face, not row.get("room", false))
		if back > RISE_M and row.get("housing", "") != "":
			_need_roof.get_or_add(row["housing"], []).append("%s %s, %.1f m" % [map_id, row["name"], back])
		var drop := _drop(ground, at, face)
		var below := "ground lies %.1f m below its floor within %.0f m of its face %s" % [drop, RUN_M, face]
		var stands: Array = game.world.activities.sites.filter(func(s) -> bool:
			return is_instance_valid(s) and s.id == "cracked_cache" and Vector2(s.global_position.x, s.global_position.z).distance_to(at) < 2.0)
		if drop <= CLIMB_M or stands.is_empty():
			_t.check("%s %s has a level run-up" % [map_id, row["name"]], drop <= CLIMB_M, below)
		else:
			await _breaks(game, "%s %s" % [map_id, row["name"]], stands[0], below)
	return rows.size()


# Where the room's face stands: the spot moved CACHE_LANE_OFFSET out along its face (activities.gd).
func _front(row: Dictionary) -> Vector2:
	return Vector2(float(row["at"][0]), float(row["at"][1])) + _face(row) * Activities.CACHE_LANE_OFFSET


func _face(row: Dictionary) -> Vector2:
	return Vector2(float(row["face"][0]), float(row["face"][1])).normalized()


# How far the run-up lies below the room's floor at its lowest, on three lanes across the face.
func _drop(ground: Callable, at: Vector2, face: Vector2) -> float:
	var y0: float = ground.call(at.x, at.y)
	var side := Vector2(-face.y, face.x)
	var deepest := -INF
	for lane in [-Activities.WALL_HALF_W * 0.5, 0.0, Activities.WALL_HALF_W * 0.5]:
		for d in range(2, int(RUN_M) + 1, 2):
			var p: Vector2 = at + face * float(d) + side * lane
			deepest = maxf(deepest, y0 - ground.call(p.x, p.y))
	return deepest


func _authored(m, s) -> bool:
	var at := Vector2(s.global_position.x, s.global_position.z)
	for row in m.activity_sites:
		if String(row["id"]) == "cracked_cache" and Vector2(row["at"]).distance_to(at) < 10.0:
			return true
	return false
