extends SceneTree

# A ball that falls out of a park comes back to ground it stood on, moving along its road, and stays there: from 60 points
# outside and below each of the six parks it is brought back once and not again within ten seconds, with nobody steering.
# Then the running game: a ball that rolls off the back of the Islands' first deck is on a deck again, by the net or by one
# rescue, and is not brought back a second time.
# Behind the Dam's edge walls a ball that rests, turns back or rolls on is back in the park after five seconds, and
# nothing a park offers lies on ground that counts as behind.
# Planted: a keeper that remembers the edge of the park.
# PLANT --plant-whole-map -> [60 Hz: behind the wall a ball is lost after five seconds, in the park never]: a play area as large as the map, so that nothing lies behind anything
# Nor is ground whose road leads over the edge of the park: LEADS_OUT names one.
# The lip of a drop is no such place, a ball falls from it or stops at its edge: LIPS names one.
# Where a road between rock and a drop has named places (BackPlaces), a ball that went over the edge comes back to the one
# it rolled past: ten balls from each roll along the road, fall nowhere and touch no rock in the first second.
# None lies where an awake crew can shoot.
# Planted: named places off the road, in a rock, under a roof, at a drop, facing one, and beside a crew.

const BackPlaces := preload("res://src/world/back_places.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Secrets := preload("res://src/core/secrets.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARKS := [["park_dam", "park_crown"], ["park_flume", "park_islands"], ["park_pit", "park_sinkhole"]]
const BALLS := 60
const ROLL_S := 1.6
const STAYS_S := 10.0
const SLOWEST := 12.0

const OFFERS := ["home_rows", "activity_rows", "rescue_rows", "contraption_rows", "event_rows", "survival_rows"]
# In the Dam: beyond the east wall, at the outer foot of the east and of the west wall; then the crest where the trebuchet
# lets a ball down, the crest over the hall, the rim road and the yard.
const BEHIND := [Vector3(352, 101, 660), Vector3(334, 101, 660), Vector3(-321, 101, 420)]
const PARK := [Vector3(55, 102, 644), Vector3(0, 133, 740), Vector3(40, 101, 700), Vector3(110, 54, 300), Vector3(0, 1, 545)]
# On the land above, two metres from the round shaft, a hundred metres deep.
const LIPS := {"park_sinkhole": Vector2(-16.0, 416.0)}
# Ground behind the back cliff, where the only way home leads out of the play area.
const BEHIND_CLIFF := {"park_pit": Vector2(48.0, -736.0)}
# Behind the start, the far side of the tip: it slopes to the edge of the land.
const LEADS_OUT := {"park_pit": Vector2(40.0, -744.0)}
const NAMED_BALLS := 10
const NAMED_S := 6.0
const DROP_M := 16.0
const HEADROOM_M := 20.0
const CREW_SPARE_M := 5.0
# A face steeper than this is a wall to the ball.
const WALL_UP := 0.5

var _t := T.new("park_way_back_test")
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 41
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--behind":
			_five_seconds()
			await _behind_the_wall()
			quit(_t.verdict())
			return
		if arg.begins_with("--parks="):
			for id in arg.trim_prefix("--parks=").split(","):
				await _park(id)
			quit(_t.verdict())
			return
	var base := OS.get_user_data_dir().path_join("way-back-%d" % OS.get_process_id())
	var jobs := PARKS.map(func(ids: Array) -> Dictionary:
		return {"script": "res://tests/park_way_back_test.gd", "home": base.path_join(ids[0]), "args": ["--parks=" + ",".join(ids)]})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 240.0):
		for line in String(result["log"]).split("\n"):
			if "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("%s: sixty lost balls each come back once, onto ground, moving" % " and ".join(PARKS[i]), result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	_five_seconds()
	await _off_the_back()
	await _behind_the_wall()
	quit(_t.verdict())


func _table(id: String):
	var script := GDScript.new()
	script.source_code = "extends RefCounted\nconst DEFS := [{\"map\": \"%s\", \"stage\": 1, \"world\": 1}]\n" % id
	script.reload()
	return script


func _park(id: String) -> void:
	var terrain = Terrain.new(_table(id))
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain.build(world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	var graph = load("res://src/world/activities.gd").shared_graph("res://assets/park/%s/graph.bin" % id)
	var inside: Rect2 = terrain.map().play_rect
	var good := range(graph.node_count()).filter(func(n: int) -> bool: return n < graph.SIDE * graph.SIDE and SafeGround.good(graph, inside, n))
	_t.check("%s has places a ball can come back to" % id, good.size() > 100, str(good.size()))
	_t.check("%s: planted, the park's own corner is none" % id, not SafeGround.good(graph, terrain.map().play_rect, 0))
	if LEADS_OUT.has(id):
		var at: Vector2 = LEADS_OUT[id]
		@warning_ignore("return_value_discarded")
		_t.check("%s: ground whose road leads out of the park is none" % id, not SafeGround.good(graph, inside, ParkGraph.lattice_index(at.x, at.y)))
	if LIPS.has(id):
		_lip(id, terrain, graph)
	if BEHIND_CLIFF.has(id):
		_behind_cliff(id, terrain, graph, good[good.size() >> 1])
	var named := BackPlaces.of(id)
	if not named.is_empty():
		await _named_places(id, terrain, graph, named)
	var astray := []
	for key: String in OFFERS:
		for row: Dictionary in terrain.map().park.get(key, []):
			for field: String in ["at", "target", "to"]:
				var at = row.get(field)
				if at is Array and at.size() >= 2 and SafeGround.beyond(graph, terrain.map().play_rect, Vector3(at[0], 0.0, at[-1])):
					astray.append("%s %s" % [row.id, field])
	_t.eq("%s: nothing it offers lies where a ball counts as lost" % id, astray, [])
	var tuning := Tuning.new()
	var balls := []
	for i in BALLS:
		var player := PlayerBall.new()
		var events := GameEvents.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(tuning, events, terrain.spawn_point(1))
		player.set_process(false)
		var node: int = good[_rng.randi() % good.size()]
		var keeper = _keeper(terrain, graph, BackPlaces.of(id))
		player.reset_to(terrain.drop_point(graph.px[node], graph.pz[node], 1.1), keeper.velocity())
		balls.append({"player": player, "keeper": keeper, "backs": 0, "stood": false, "first": -1.0, "slow": INF, "at": Vector3.ZERO})
	var tick := 1.0 / Engine.physics_ticks_per_second
	var clock := 0.0
	var thrown := false
	while clock < ROLL_S + STAYS_S:
		await physics_frame
		clock += tick
		if not thrown and clock >= ROLL_S:
			thrown = true
			for i in BALLS:
				balls[i]["player"].reset_to(_lost(terrain, i), Vector3(_rng.randf_range(-40.0, 40.0), 0.0, _rng.randf_range(-40.0, 40.0)))
			continue
		for ball: Dictionary in balls:
			_step(terrain, ball, tick, thrown, clock)
	var lost := balls.filter(func(b: Dictionary) -> bool: return b["backs"] != 1)
	var places := []
	for b: Dictionary in lost:
		places.append("%d times from %s" % [b["backs"], b["at"]])
	_t.check("%s: each of %d lost balls comes back once" % [id, BALLS], lost.is_empty(), str(places.slice(0, 6)))
	_t.check("%s: and stands on ground" % id, balls.all(func(b: Dictionary) -> bool: return b["stood"]))
	var slow := balls.filter(func(b: Dictionary) -> bool: return b["slow"] < SLOWEST)
	_t.check("%s: moving when it does" % id, slow.is_empty(), str(slow.map(func(b: Dictionary) -> String: return "%.1f m/s at %s" % [b["slow"], b["at"]]).slice(0, 6)))
	world.queue_free()
	for i in 4:
		await physics_frame


# A ball rolls over the lip and on, and is lost: it comes back somewhere else.
func _lip(id: String, terrain, graph) -> void:
	var lip: Vector2 = LIPS[id]
	var keeper = _keeper(terrain, graph, BackPlaces.of(id))
	for at: Vector2 in [lip, lip + Vector2(8.0, 0.0)]:
		keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(at.x, terrain.height(at.x, at.y) + 1.0, at.y), Vector3(16.0, 0.0, 0.0), true)
	_t.check("%s: a ball lost at the lip at %s does not come back to it" % [id, lip], keeper.place() != lip, str(keeper.place()))


# A ball rolls on good ground and then behind the cliff: the good ground is still where it comes back to.
func _behind_cliff(id: String, terrain: Terrain, graph: SafeGround.ParkGraph, node: int) -> void:
	var first := Vector2(graph.px[node], graph.pz[node])
	var strip: Vector2 = BEHIND_CLIFF[id]
	var keeper: SafeGround = _keeper(terrain, graph, BackPlaces.of(id))
	for at: Vector2 in [first, first, strip, strip + Vector2(8.0, 0.0), strip + Vector2(16.0, 0.0)]:
		var height: float = graph.py[SafeGround.ParkGraph.lattice_index(at.x, at.y)]
		keeper.roll(SafeGround.LOOK_EVERY_S, Vector3(at.x, height + 1.0, at.y), Vector3(16.0, 0.0, 0.0), true)
	var _ok := _t.check("%s: a ball behind the cliff at %s does not come back there" % [id, strip], keeper.place() == first, str(keeper.place()))


func _named_places(id: String, terrain, graph, named: Array) -> void:
	for row: Dictionary in named:
		_t.check("%s: the named place %s is sound" % [id, row["at"]], _faults(terrain, graph, row).is_empty(), str(_faults(terrain, graph, row)))
	await _planted(id, terrain, graph, named[0])
	var balls := []
	for row: Dictionary in named:
		var way := Vector2(row["way"]).normalized()
		var at: Vector2 = row["at"]
		var side := Vector2(way.y, -way.x)
		var lip := side * _lip_away(terrain, at, side)
		for i in NAMED_BALLS:
			# Rolls past at the edge, faster or slower and a little earlier or later, and is lost.
			var keeper = _keeper(terrain, graph, named)
			var speed := lerpf(8.0, 32.0, float(i) / (NAMED_BALLS - 1))
			var from := at + lip + way * lerpf(-12.0, 12.0, float(i * 3 % NAMED_BALLS) / (NAMED_BALLS - 1))
			for step in 2:
				var on := from + way * speed * SafeGround.LOOK_EVERY_S * step
				keeper.roll(SafeGround.LOOK_EVERY_S, terrain.drop_point(on.x, on.y, Tuning.RADIUS), Vector3(way.x, 0.0, way.y) * speed, true)
			var player := PlayerBall.new()
			var events := GameEvents.new()
			root.add_child(events)
			root.add_child(player)
			player.source = Intent.Scripted.new()
			player.setup(Tuning.new(), events, terrain.spawn_point(1))
			player.set_process(false)
			player.active_body().collision_layer = 0
			var back: Vector2 = keeper.place()
			player.reset_to(terrain.drop_point(back.x, back.y), keeper.velocity())
			balls.append({"player": player, "events": events, "at": at, "back": back, "height": terrain.height(back.x, back.y),
				"way": Vector3(way.x, 0.0, way.y), "heading": keeper.velocity().normalized(), "slow": -1.0, "fell": 0.0, "wall": false})
	var tick := 1.0 / Engine.physics_ticks_per_second
	var clock := 0.0
	while clock < NAMED_S:
		await physics_frame
		clock += tick
		for ball: Dictionary in balls:
			var state = ball["player"].state
			if ball["slow"] < 0.0 and state.on_floor():
				ball["slow"] = Vector2(state.velocity.x, state.velocity.z).length()
			ball["fell"] = maxf(ball["fell"], ball["height"] - ball["player"].ball_position().y)
			if clock <= 1.0:
				ball["wall"] = ball["wall"] or _at_wall(ball["player"].active_body())
	for row: Dictionary in named:
		var mine := balls.filter(func(b: Dictionary) -> bool: return b["at"] == row["at"])
		var most := 0.0
		var slowest := INF
		var shortest := INF
		for b: Dictionary in mine:
			most = maxf(most, b["fell"])
			slowest = minf(slowest, b["slow"])
			shortest = minf(shortest, Vector2(b["player"].ball_position().x, b["player"].ball_position().z).distance_to(b["back"]))
		var name := "%s: %d balls lost at the edge by %s" % [id, mine.size(), row["at"]]
		_t.check(name + " come back to it, facing along the road", mine.all(func(b: Dictionary) -> bool: return b["back"] == row["at"] and b["heading"].dot(b["way"]) > 0.99))
		_t.check(name + " fall nowhere in %d seconds" % int(NAMED_S), most <= DROP_M, "at most %.1f m, and roll %.0f m or more" % [most, shortest])
		_t.check(name + " come back moving", slowest >= SLOWEST, "slowest %.1f m/s" % slowest)
		_t.check(name + " touch no rock in the first second", not mine.any(func(b: Dictionary) -> bool: return b["wall"]))
	for ball: Dictionary in balls:
		ball["player"].queue_free()
		ball["events"].queue_free()
	await physics_frame


func _keeper(terrain, graph, named: Array):
	return SafeGround.new(graph, terrain.map().play_rect, terrain.map().spawn, terrain.entry_heading(1), terrain.free_run, named)


# How far from `at` a road goes on before it drops, towards that side of it which drops.
func _lip_away(terrain, at: Vector2, side: Vector2) -> float:
	for away in range(2, 40, 2):
		for turn in [1.0, -1.0]:
			var there: Vector2 = at + side * away * turn
			if terrain.height(at.x, at.y) - terrain.height(there.x, there.y) > DROP_M:
				return (away - 4) * turn
	return 0.0


# What is wrong with a named place, nothing when it is sound.
func _faults(terrain, graph, row: Dictionary) -> Array:
	var out := []
	var at: Vector2 = row["at"]
	var ground: float = terrain.height(at.x, at.y)
	var node: int = graph.lattice_index(at.x, at.y)
	if not SafeGround.good_by_rock(graph, terrain.map().play_rect, at) or absf(graph.py[node] - ground) > SafeGround.LEVEL_M:
		out.append("no ground a ball rolls on")
	for x in range(-int(DROP_M), int(DROP_M) + 1, 2):
		for z in range(-int(DROP_M), int(DROP_M) + 1, 2):
			if Vector2(x, z).length() <= DROP_M and ground - terrain.height(at.x + x, at.y + z) > DROP_M and not "a drop" in out:
				out.append("a drop")
	var space := root.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = ball
	room.collision_mask = ParkRecipes.WORLD_LAYER
	room.transform.origin = terrain.drop_point(at.x, at.y)
	if not space.intersect_shape(room, 1).is_empty():
		out.append("no room")
	var up := PhysicsRayQueryParameters3D.create(room.transform.origin, room.transform.origin + Vector3.UP * HEADROOM_M, ParkRecipes.WORLD_LAYER)
	if not space.intersect_ray(up).is_empty():
		out.append("a roof")
	var way := Vector2(row["way"]).normalized()
	if not terrain.free_run(at, Vector3(way.x, 0.0, way.y)):
		out.append("no way off")
	for ahead in range(2, 42, 2):
		var there: Vector2 = at + way * ahead
		if ground - terrain.height(there.x, there.y) > DROP_M:
			out.append("faces a drop")
			break
	for crew: Dictionary in _crews(terrain):
		if crew["at"].distance_to(room.transform.origin) < crew["reach"] + CREW_SPARE_M:
			out.append("a crew in reach")
			break
	return out


# Where the park's awake crews stand, at their post and at the wards of their site, and how far they shoot.
func _crews(terrain) -> Array:
	var park: Dictionary = terrain.map().park
	var sites := {}
	for row: Dictionary in park["park_rows"]:
		sites[row["id"]] = Vector2(row["at"][0], row["at"][1])
	var out := []
	for home: Dictionary in park.get("home_rows", []):
		if home.get("dormant", false):
			continue
		var stands := []
		var post = home.get("post")
		if post is Dictionary:
			stands.append(Vector2(post["at"][0], post["at"][1]))
		elif sites.has(home["site"]):
			stands.append(sites[home["site"]])
		for ward: Dictionary in Secrets.ward_sites(park):
			if ward["site"] == home["site"]:
				stands.append(ward["at"])
		for stand: Vector2 in stands:
			out.append({"at": terrain.drop_point(stand.x, stand.y), "reach": _reach(home["enemy"]), "id": home["id"]})
	return out


# The longest range an enemy's own script names.
func _reach(enemy: String) -> float:
	var most := 0.0
	var script: Script = load("res://src/combat/%s.gd" % enemy)
	var named := script.get_script_constant_map()
	for key: String in named:
		if key.ends_with("RANGE") and (named[key] is float or named[key] is int):
			most = maxf(most, named[key])
	return most


func _planted(id: String, terrain, graph, row: Dictionary) -> void:
	var at: Vector2 = row["at"]
	var way := Vector2(row["way"]).normalized()
	var side := Vector2(way.y, -way.x)
	var lip := _lip_away(terrain, at, side)
	var out := side * signf(lip)
	var cases := [["a drop", at + out * absf(lip), way], ["faces a drop", at, out], ["no ground a ball rolls on", at - out * 16.0, way]]
	for case: Array in cases:
		var found := _faults(terrain, graph, {"at": case[1], "way": case[2]})
		_t.check("%s: planted, a named place with %s is found out" % [id, case[0]], case[0] in found, str(found))
	var crews := _crews(terrain)
	_t.check("%s: its crews and how far they shoot are known" % id, not crews.is_empty() and crews.all(func(c: Dictionary) -> bool: return c["reach"] > 0.0), str(crews))
	var by_crew := Vector2(crews[0]["at"].x + 8.0, crews[0]["at"].z)
	_t.check("%s: planted, a named place with a crew in reach is found out" % id, "a crew in reach" in _faults(terrain, graph, {"at": by_crew, "way": way}))
	for case: Array in [["no room", 0.0], ["a roof", 8.0], ["no way off", 0.0]]:
		var block := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(4.0, 4.0, 4.0)
		block.add_child(shape)
		root.add_child(block)
		var there := at + (way * 6.0 if case[0] == "no way off" else Vector2.ZERO)
		block.global_position = terrain.drop_point(there.x, there.y) + Vector3.UP * case[1]
		await physics_frame
		await physics_frame
		var found := _faults(terrain, graph, row)
		_t.check("%s: planted, a named place with %s is found out" % [id, case[0]], case[0] in found, str(found))
		block.queue_free()
		await physics_frame
		await physics_frame


func _at_wall(body: RigidBody3D) -> bool:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	for i in state.get_contact_count():
		if state.get_contact_local_normal(i).y < WALL_UP:
			return true
	return false


# Below the ground, or outside the map, all round it.
func _lost(terrain, i: int) -> Vector3:
	var angle := TAU * i / BALLS
	var way := Vector3(sin(angle), 0.0, cos(angle))
	if i % 2 == 0:
		return way * 1150.0 + Vector3.UP * 40.0
	var at := way * _rng.randf_range(80.0, 700.0)
	return Vector3(at.x, terrain.floor_height(at.x, at.z) - Flow.RESCUE_DEPTH - 6.0, at.z)


func _step(terrain, ball: Dictionary, tick: float, thrown: bool, clock: float) -> void:
	var player: PlayerBall = ball["player"]
	var p := player.ball_position()
	var v: Vector3 = player.state.velocity
	if thrown and (not terrain.contains(p) or p.y <= terrain.floor_height(p.x, p.z) - Flow.RESCUE_DEPTH):
		ball["backs"] += 1
		var at: Vector2 = ball["keeper"].place()
		ball["at"] = terrain.drop_point(at.x, at.y)
		ball["first"] = clock
		player.reset_to(ball["at"], ball["keeper"].velocity())
		return
	ball["keeper"].roll(tick, p, v, player.state.on_floor())
	if ball["backs"] > 0 and player.state.on_floor() and not ball["stood"]:
		ball["stood"] = absf(p.y - terrain.height(p.x, p.z)) < 3.0
		ball["slow"] = Vector2(v.x, v.z).length()


func _off_the_back() -> void:
	StageLocks.active = false
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	game.flow.enter_stage(5, Vector3.ZERO, false)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	game.player.reset_to(Vector3(0.0, 112.35, -762.0), Vector3(0.0, 0.0, -30.0))
	var backs := 0
	var deck := true
	var stood := false
	var before: Vector3 = game.player.ball_position()
	for i in 12 * Engine.physics_ticks_per_second:
		await physics_frame
		var ball: Vector3 = game.player.ball_position()
		if ball.distance_to(before) > 5.0:
			backs += 1
			deck = deck and ball.z > -750.0 and ball.y > 95.0
		stood = stood or i > Engine.physics_ticks_per_second * 2 and game.player.state.grounded
		before = ball
	_t.check("off the back of the first deck, the ball stands on a deck again and was brought back once at most", stood and backs <= 1, "%d times" % backs)
	_t.check("and onto that deck", deck)


func _dam_rect(park: Dictionary) -> Rect2:
	if T.plant_active("--plant-whole-map"):
		return Rect2(-800.0, -800.0, 1600.0, 1600.0)
	var r: Array = park["play_rect"]
	return Rect2(r[0], r[1], r[2], r[3])


func _five_seconds() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var graph = load("res://src/world/activities.gd").shared_graph("res://assets/park/park_dam/graph.bin")
	for hz: int in [60, 90, 120]:
		var after := []
		for at: Vector3 in BEHIND + PARK:
			var keeper := SafeGround.new(graph, _dam_rect(park), Vector2.ZERO, Vector3.BACK, func(_at: Vector2, _way: Vector3) -> bool: return true)
			var ticks := 0
			while not keeper.strayed() and ticks < 12 * hz:
				keeper.roll(1.0 / hz, at, Vector3.ZERO, true)
				ticks += 1
			after.append(roundi(10.0 * ticks / hz) / 10.0)
		_t.eq("%d Hz: behind the wall a ball is lost after five seconds, in the park never" % hz, after, [5.0, 5.0, 5.0, 12.0, 12.0, 12.0, 12.0, 12.0])


func _behind_the_wall() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	var hz := Engine.physics_ticks_per_second
	for i in 2 * hz:
		await physics_frame
	var rect: Rect2 = game.ctx.terrain.map().play_rect
	for case: Array in [["rests", BEHIND[1], Vector3.ZERO], ["turns back", BEHIND[0], Vector3.LEFT], ["rolls on", BEHIND[0], Vector3.RIGHT]]:
		var way: Vector3 = case[2]
		game.player.reset_to(Vector3(case[1].x, game.ctx.terrain.height(case[1].x, case[1].z) + 1.1, case[1].z), way * 14.0)
		if way != Vector3.ZERO:
			game.camera.snap(way)
		game.player.source.hold = {"move": Vector2(0, 1) if way != Vector3.ZERO else Vector2.ZERO}
		var back := -1.0
		var backs := 0
		var before: Vector3 = game.player.ball_position()
		for i in 9 * hz:
			await physics_frame
			var ball: Vector3 = game.player.ball_position()
			if ball.distance_to(before) > 8.0:
				backs += 1
				if back < 0.0:
					back = float(i) / hz
					game.player.source.hold = {}
			before = ball
		_t.check("behind the wall, a ball that %s is back in the park once, after five seconds" % case[0], back > 4.5 and back < 6.0 and backs == 1 and rect.has_point(Vector2(before.x, before.z)),
			"%.1f s, %d times, now at %s" % [back, backs, before.round()])
	var rest: Vector3 = PARK[0]
	game.player.reset_to(Vector3(rest.x, game.ctx.terrain.height(rest.x, rest.z) + 1.1, rest.z), Vector3.ZERO)
	var moved := 0.0
	for i in 8 * hz:
		var before: Vector3 = game.player.ball_position()
		await physics_frame
		moved = maxf(moved, game.player.ball_position().distance_to(before))
	_t.check("and one that rests where the trebuchet lets it down stays", moved < 2.0, "%.1f m in one step" % moved)
