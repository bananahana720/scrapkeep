extends SceneTree

# Run headless with --fixed-fps matching -- --hz=60 (or 90, 120). Each clock replays
# the same seeded drops. Use real Jolt contacts and passive drag, no steering, sail,
# enemies, or Flow rescue. Stop at the first point where Flow would have to intervene.
const Terrain := preload("res://src/world/terrain.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const LIMIT_S := 30
const SAMPLE_SEED := 672649
const POOL := 64

class Islands:
	const DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var terrain
var tuning
var rng := RandomNumberGenerator.new()
var hz := 90
var count := 2000
# Only balls that flew out over the gate.
var past_gate := false
# Only these samples, each told tick by tick when the net changes what it does.
var only := PackedInt32Array()
var next := 0
var costs := PackedInt64Array()


func _initialize() -> void:
	rng.seed = SAMPLE_SEED
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			hz = int(arg.trim_prefix("--hz="))
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		past_gate = past_gate or arg == "--past-gate"
		if arg.begins_with("--seed="):
			rng.seed = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--only="):
			for number in arg.trim_prefix("--only=").split(","):
				only.append(int(number))
			only.sort()
	Engine.physics_ticks_per_second = hz
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	tuning = Tuning.new()
	terrain = Terrain.new(Islands)
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain.build(world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	var trials := []
	for i in mini(only.size() if only else count, POOL):
		var player := PlayerBall.new()
		var events := GameEvents.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(tuning, events, terrain.spawn_point(1))
		player.set_process(false)
		player.kit.open_sky = true
		trials.append(_drop(player))
	while not trials.is_empty():
		await physics_frame
		for i in range(trials.size() - 1, -1, -1):
			var trial: Dictionary = trials[i]
			if _done(trial):
				if next < (only[-1] if only else count):
					trials[i] = _drop(trial.player)
				else:
					trial.player.set_frozen(true)
					trials.remove_at(i)
	costs.sort()
	print("CATCH_US hz=%d n=%d median=%d p95=%d p99=%d max=%d over_ms=%d" % [
		hz, costs.size(), costs[costs.size() >> 1], costs[int(costs.size() * 0.95)],
		costs[int(costs.size() * 0.99)], costs[-1], costs.size() - costs.bsearch(1001)])
	quit()


func _drop(player: PlayerBall) -> Dictionary:
	var trial := _sample(player)
	while only and next not in only:
		trial = _sample(player)
	return trial


func _sample(player: PlayerBall) -> Dictionary:
	var rect: Rect2 = terrain.map().play_rect
	var start := Vector3.ZERO
	var net_y: float = terrain.map().sky_below()
	while true:
		start = Vector3(rng.randf_range(rect.position.x, rect.end.x), net_y - 0.1,
			rng.randf_range(rect.position.y, rect.end.y))
		if terrain.height(start.x, start.z) < net_y - Tuning.RADIUS:
			break
	var angle := rng.randf_range(0.0, TAU)
	var way := Vector3(sin(angle), 0.0, cos(angle))
	var speed := rng.randf_range(0.0, 60.0)
	var fall := rng.randf_range(0.0, 60.0)
	if past_gate:
		var gate: Vector2 = terrain.map().gate_slots[1]["at"]
		angle = rng.randf_range(-0.35, 0.35)
		way = Vector3(sin(angle), 0.0, cos(angle))
		speed = rng.randf_range(15.0, 45.0)
		fall = rng.randf_range(25.0, 40.0)
		start = Vector3(gate.x + rng.randf_range(-60.0, 60.0), net_y - 0.1, gate.y + rng.randf_range(70.0, 100.0))
	player.reset_to(start, way * speed + Vector3.DOWN * fall)
	var net = CatchNet.made_for(terrain.map(), tuning.f("gravity"), terrain.heights)
	next += 1
	return {"player": player, "net": net, "way": way, "ticks": 0, "throws": 0,
		"start": [hz, next, start.x, start.z, speed, rad_to_deg(angle), fall]}


func _done(trial: Dictionary) -> bool:
	var player: PlayerBall = trial.player
	var p := player.shown_position()
	var v: Vector3 = player.state.velocity
	var net: CatchNet = trial.net
	var result := ""
	if not terrain.contains(p):
		result = "outside"
	elif p.y <= terrain.floor_height(p.x, p.z) - Flow.RESCUE_DEPTH:
		result = "buried"
	elif player.state.on_floor() and terrain.height(p.x, p.z) > terrain.map().sky_below():
		result = "deck"
	elif trial.ticks >= hz * LIMIT_S:
		result = "timeout"
	if result != "":
		# Hz, sample, start x/z, planar speed, heading degrees, fall speed, outcome,
		# throws, seconds, final planar speed, final x/y/z, net state, final velocity x/z.
		print("DROP ", JSON.stringify(trial.start + [result, trial.throws, float(trial.ticks) / hz,
			player.state.planar_speed(), p.x, p.y, p.z, net.state, v.x, v.z]))
		return true
	var before := Time.get_ticks_usec()
	var push := net.step(1.0 / hz, p, v, trial.way)
	var elapsed := Time.get_ticks_usec() - before
	if only and net.state != trial.get("state", ""):
		trial.state = net.state
		print("TELL %d %.2fs %s at %.0f/%.0f/%.0f going %.0f/%.0f/%.0f" % [trial.start[1], float(trial.ticks) / hz, net.state, p.x, p.y, p.z, v.x, v.y, v.z])
	if not net.facts.is_empty():
		costs.append(elapsed)
	if CatchNet.THROW in net.facts:
		trial.throws += 1
		player.refresh_air()
	if push != Vector3.ZERO:
		player.add_external_accel(push)
	trial.ticks += 1
	return false
