extends SceneTree

# How often do the two blows of the Islands' Warden meet a ball that does nothing, one that weaves, and one that
# brakes, jumps, boosts or turns away? Real balls on the real bowl, the fight's own marks.
#   godot --headless --audio-driver Dummy --fixed-fps 90 --path sketches/core-loop --script res://tools/isle_attack_dodges.gd
# DODGE lines: hit / tried for each blow, speed and answer.
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Islands := preload("res://src/combat/warden_islands.gd")

const HZ := 90
const POOL := 48
const SPEEDS := [14.0, 24.0, 30.0]
const ANSWERS := ["nothing", "weave", "brake", "jump", "boost", "turn"]
const PLACES := 12
const RING_M := 90.0
const CENTRE := Vector3(0, 0, 520)
# The ball rolls so long before the blow is aimed, and its pilot needs so long to answer.
const RUN_UP_S := 0.6
const REACT_S := 0.3
const WEAVE_DEG := 15.0
const WEAVE_S := 1.7

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var terrain
var jobs: Array[Dictionary] = []
var tally := {}
var _world: Node3D


func _initialize() -> void:
	Engine.physics_ticks_per_second = HZ
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	terrain = Terrain.new(Park.new())
	_world = Node3D.new()
	root.add_child(_world)
	_world.add_child(Camera3D.new())
	terrain.build(_world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	for blow in ["whip1", "whip2", "whip3", "ballast"]:
		for speed: float in SPEEDS:
			for answer: String in ANSWERS:
				tally["%s at %d, %s" % [blow, speed, answer]] = [0, 0]
				for k in PLACES:
					jobs.append({"blow": blow, "speed": speed, "answer": answer, "k": k})
	var trials: Array[Dictionary] = []
	for i in mini(POOL, jobs.size()):
		var player := PlayerBall.new()
		var events := GameEvents.new()
		_world.add_child(events)
		_world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(Tuning.new(), events, terrain.spawn_point(1))
		player.set_process(false)
		trials.append(_start(player))
	while not trials.is_empty():
		await physics_frame
		for i in range(trials.size() - 1, -1, -1):
			if not _step(trials[i]):
				continue
			var player = trials[i].player
			if jobs.is_empty():
				player.set_frozen(true)
				trials.remove_at(i)
			else:
				trials[i] = _start(player)
	for key: String in tally:
		print("DODGE %s: %d / %d" % [key, tally[key][0], tally[key][1]])
	quit()


# Twelve places round the bowl, each ball a little to the side of the middle and so on another line past every rope's foot.
func _start(player) -> Dictionary:
	var job: Dictionary = jobs.pop_back()
	var turn: float = TAU * job.k / PLACES
	var from := CENTRE + Vector3.BACK.rotated(Vector3.UP, turn) * RING_M
	from.y = terrain.height(from.x, from.z) + Tuning.RADIUS * 1.05
	var way := Vector3.FORWARD.rotated(Vector3.UP, turn + 0.35)
	player.source.hold = {"move": Vector2(0, 1)}
	player.drive_basis = Basis.looking_at(way)
	player.reset_to(from, way * float(job.speed))
	return {"player": player, "job": job, "way": way, "tick": 0, "mark": null, "aimed": 0, "warn": 0.0}


func _step(trial: Dictionary) -> bool:
	trial.tick += 1
	var player = trial.player
	var job: Dictionary = trial.job
	var now := float(trial.tick) / HZ
	var v: Vector3 = player.state.velocity
	var flat := v.slide(Vector3.UP)
	if job.answer == "weave":
		var swing := deg_to_rad(WEAVE_DEG) * sin(TAU * (now / WEAVE_S + float(job.k) * 0.618))
		var heading: Vector3 = trial.way.rotated(Vector3.UP, swing)
		player.state.velocity = heading * flat.length() + Vector3.UP * v.y
		player.drive_basis = Basis.looking_at(heading)
	if trial.mark == null:
		# It keeps the speed that is asked about until the blow is aimed.
		player.state.velocity = player.state.velocity.slide(Vector3.UP).normalized() * float(job.speed) + Vector3.UP * v.y
		if now < RUN_UP_S:
			return false
		var at: Vector3 = player.shown_position()
		v = player.state.velocity
		var ballast: bool = job.blow == "ballast"
		trial.mark = Islands.ballast_mark(_world, terrain, at, v) if ballast else Islands.whip_mark(_world, terrain, String(job.blow).right(1).to_int() - 1, at, v)
		trial.warn = Islands.BALLAST_WARN if ballast else Islands.PLUCK_WARN
		trial.aimed = trial.tick
		return false
	var since := float(trial.tick - trial.aimed) / HZ
	if since >= REACT_S and since - REACT_S < 1.5 / HZ:
		match job.answer:
			"brake":
				player.source.hold = {"brake_held": true}
			"jump":
				player.source.press = {"jump_pressed": true}
				player.source.hold = {"move": Vector2(0, 1), "jump_held": true}
			"boost":
				player.source.press = {"boost_pressed": true}
			"turn":
				player.drive_basis = Basis.looking_at(trial.way.rotated(Vector3.UP, PI * 0.5))
	if since < trial.warn:
		return false
	var row: Array = tally["%s at %d, %s" % [job.blow, job.speed, job.answer]]
	row[0] += int(trial.mark.contains(player.shown_position()))
	row[1] += 1
	trial.mark.queue_free()
	return true
