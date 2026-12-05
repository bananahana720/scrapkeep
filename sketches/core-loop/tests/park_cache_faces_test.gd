extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Activities := preload("res://src/world/activities.gd")
const Secrets := preload("res://src/core/secrets.gd")

const NEAR_M := 8.0
const RISE_M := 4.0
const BACK_M := 20.0
const RUN_M := 16.0
const CLIMB_M := 2.0
const OLD_BEND := Vector2(42.0, -136.0)
const OLD_LEDGE := {"at": [-184, 488], "face": [0, -1]}
const OLD_POWERHOUSE := {"at": [120, 488], "face": [0, -1]}
const FIN_DRAFT := {"at": [44, -243], "face": [0, -1]}

var _t := T.new("park_cache_faces_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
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
		for s in game.world.activities.sites:
			if not is_instance_valid(s) or s.id != "cracked_cache" or not (s.has_meta("find") or _authored(m, s)):
				continue
			caches += 1
			var face: Vector2 = s.rule["face"]
			var at := Vector2(s.global_position.x, s.global_position.z)
			var rise := _rise(game, at, face)
			_t.check("%s %s opens onto reachable ground" % [map_id, s.name], rise <= RISE_M,
				"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
			var back := _back_rise(game, at, face)
			_t.check("%s %s stands clear of a ledge above" % [map_id, s.name], back <= RISE_M,
				"ground rises %.1f m within %.0f m behind its back wall" % [back, BACK_M])
		spots += _secret_spots(game, map_id)
		if map_id == "park_dam":
			var drop := _drop(game, _front(OLD_LEDGE), _face(OLD_LEDGE))
			_t.check("planted: the radio's old service_ledge spot fails the mouth check", drop > CLIMB_M, "%.1f m" % drop)
			var ramp := _drop(game, _front(OLD_POWERHOUSE), _face(OLD_POWERHOUSE))
			_t.check("planted: the seep's old powerhouse spot fails the mouth check", ramp > CLIMB_M, "%.1f m" % ramp)
			var fin := _back_rise(game, _front(FIN_DRAFT), _face(FIN_DRAFT), true)
			_t.check("planted: the radio's slot_fin_far draft fails the side-wall back check", fin > RISE_M, "%.1f m" % fin)
		if map_id == "park_flume":
			var south := Vector2(0.0, 1.0)
			var north := _rise(game, OLD_BEND - south * 12.0, -south)
			_t.check("planted: the old bend_cache facing north fails", north > RISE_M, "%.1f m" % north)
			var under := _back_rise(game, OLD_BEND, south)
			_t.check("planted: the old bend_cache under the cliff fails", under > RISE_M, "%.1f m" % under)
	_t.check("park caches found", caches >= 8, "%d" % caches)
	var want := Secrets.ROOMS.size() + 1
	for id in Secrets.FINDS:
		want += (Secrets.FINDS[id]["spots"] as Array).size()
	_t.eq("every secret spot checked", spots, want)
	quit(_t.verdict())


func _rise(game, at: Vector2, face: Vector2) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var top := -INF
	for d in [2.0, 4.0, 6.0, NEAR_M]:
		var p: Vector2 = at + face * d
		top = maxf(top, game.ctx.terrain.height(p.x, p.y) - y0)
	return top


func _back_rise(game, at: Vector2, face: Vector2, sides := false) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var wall := at - face * (Activities.WALL_DEPTH + 0.5)
	var side := Vector2(-face.y, face.x)
	var top := -INF
	for lane in ([-Activities.WALL_HALF_W, 0.0, Activities.WALL_HALF_W] if sides else [0.0]):
		for d in [0.0, 4.0, 8.0, 12.0, 16.0, BACK_M]:
			var p: Vector2 = wall - face * d + side * lane
			top = maxf(top, game.ctx.terrain.height(p.x, p.y) - y0)
	return top


func _secret_spots(game, map_id: String) -> int:
	var rows := []
	for id in Secrets.FINDS:
		var f: Dictionary = Secrets.FINDS[id]
		if f["map"] == map_id:
			for spot in f["spots"]:
				rows.append({"name": "%s at %s" % [id, spot["site"]], "at": spot["at"], "face": spot["face"]})
	if Secrets.DOOR["map"] == map_id:
		rows.append({"name": "timed door", "at": Secrets.DOOR["at"], "face": Secrets.DOOR["face"]})
	var rule_face: Vector2 = Activities.RULES["cracked_cache"]["face"]
	for id in Secrets.ROOMS:
		if Secrets.ROOMS[id]["map"] == map_id:
			rows.append({"name": id, "at": Secrets.ROOMS[id]["at"], "face": [rule_face.x, rule_face.y], "room": true})
	for row in rows:
		var at := _front(row)
		var face := _face(row)
		var rise := _rise(game, at, face)
		_t.check("%s %s opens onto reachable ground" % [map_id, row["name"]], rise <= RISE_M,
			"ground rises %.1f m within %.0f m of its face %s" % [rise, NEAR_M, face])
		var back := _back_rise(game, at, face, not row.get("room", false))
		_t.check("%s %s stands clear of a ledge above" % [map_id, row["name"]], back <= RISE_M,
			"ground rises %.1f m within %.0f m behind its back wall" % [back, BACK_M])
		var drop := _drop(game, at, face)
		_t.check("%s %s has a level run-up" % [map_id, row["name"]], drop <= CLIMB_M,
			"ground lies %.1f m below its floor within %.0f m of its face %s" % [drop, RUN_M, face])
	return rows.size()


func _front(row: Dictionary) -> Vector2:
	return Vector2(float(row["at"][0]), float(row["at"][1])) + _face(row) * Activities.CACHE_LANE_OFFSET


func _face(row: Dictionary) -> Vector2:
	return Vector2(float(row["face"][0]), float(row["face"][1])).normalized()


func _drop(game, at: Vector2, face: Vector2) -> float:
	var y0: float = game.ctx.terrain.height(at.x, at.y)
	var side := Vector2(-face.y, face.x)
	var deepest := -INF
	for lane in [-Activities.WALL_HALF_W * 0.5, 0.0, Activities.WALL_HALF_W * 0.5]:
		for d in range(2, int(RUN_M) + 1, 2):
			var p: Vector2 = at + face * float(d) + side * lane
			deepest = maxf(deepest, y0 - game.ctx.terrain.height(p.x, p.y))
	return deepest


func _authored(m, s) -> bool:
	var at := Vector2(s.global_position.x, s.global_position.z)
	for row in m.activity_sites:
		if String(row["id"]) == "cracked_cache" and Vector2(row["at"]).distance_to(at) < 10.0:
			return true
	return false
