extends SceneTree

# A ball that falls out of a park comes back to ground it stood on, moving along its road, and stays there: from 60 points
# outside and below each of the six parks it is brought back once and not again within ten seconds, with nobody steering.
# Then the running game: a ball that rolls off the back of the Islands' first deck is on a deck again, by the net or by one
# rescue, and is not brought back a second time.
# Planted: a keeper that remembers the edge of the park.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARKS := [["park_dam", "park_crown"], ["park_flume", "park_islands"], ["park_pit", "park_sinkhole"]]
const BALLS := 60
const ROLL_S := 1.6
const STAYS_S := 10.0
const SLOWEST := 12.0

var _t := T.new("park_way_back_test")
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 41
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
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
	await _off_the_back()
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
	var good := range(graph.node_count()).filter(func(n: int) -> bool: return n < graph.SIDE * graph.SIDE and SafeGround.good(graph, terrain.map().play_rect, n))
	_t.check("%s has places a ball can come back to" % id, good.size() > 100, str(good.size()))
	_t.check("%s: planted, the park's own corner is none" % id, not SafeGround.good(graph, terrain.map().play_rect, 0))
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
		var keeper := SafeGround.new(graph, terrain.map().play_rect, terrain.map().spawn, terrain.entry_heading(1), terrain.free_run)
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
