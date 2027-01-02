extends SceneTree

# Two robots play Rivet against the same crowd on the yard's flat ground, to tell which way of playing pays.
# The near one stays with the nearest machine, leaves each blow late, rams and throws. The far one circles a long way off
# and shoots. --first=N --seeds=N --seconds=N --tough=N. The pilot comes from the dial: --tune=kit.near_miss_gunner=0..3.
# It prints one line, "RIVET {json}". It tells which tactic pays, and nothing about whether it is fun.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const TwoGuns := preload("res://src/combat/two_guns.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const CROWD := ["chaser", "chaser", "chaser", "chaser", "lobber", "chaser", "hooker", "chaser"]
const SPAWN_M := 20.0
const EDGE_M := 46.0
const FAR_M := 20.0
# How much of a warning runs before each robot steps out of it.
const LEAVES := {"near": 0.72, "far": 0.25}
# The share of blows a robot overlooks, as a person does.
const SLEEPS := 0.2
const PRESS_EVERY := 8


const NONE := {"kills": 0, "damage": 0.0, "hits": 0, "near_misses": 0, "throws": 0, "rams": 0, "sidesteps": 0, "struck": {}}


class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


var _game: Game
var _source := Intent.Scripted.new()
var _tactic := "near"
var _seconds := 40.0
# Machines of a later stage live longer than those of the yard, and only who lives strikes back.
var _tough := 2.0
var _rng := RandomNumberGenerator.new()
var _spawned := 0
var _tally := {}
var _seeds := 2
var _first := 1
var _ran := 0.0
var _sleeps := false


func _initialize() -> void:
	SimClock.ticks = true
	_rng.seed = 1
	for arg in OS.get_cmdline_user_args():
		match arg.get_slice("=", 0):
			"--seeds": _seeds = int(arg.get_slice("=", 1))
			"--first": _first = int(arg.get_slice("=", 1))
			"--tough": _tough = float(arg.get_slice("=", 1))
			"--seconds": _seconds = float(arg.get_slice("=", 1))
	RenderingServer.render_loop_enabled = false
	_run.call_deferred()


func _count(key: String) -> void:
	_tally[key] += 1


func _living() -> Array:
	return get_nodes_in_group("enemy").filter(func(enemy: Node3D) -> bool: return not enemy.is_queued_for_deletion() and not enemy.is_dead())


func _fill() -> void:
	for n in CROWD.size() - _living().size():
		var ball: Vector3 = _game.player.ball_position()
		var way := Vector2.from_angle(_rng.randf() * TAU) * SPAWN_M
		var enemy: Node3D = _game.combat.spawn_enemy(CROWD[_spawned % CROWD.size()], _game.ctx.terrain.drop_point(clampf(ball.x + way.x, -EDGE_M, EDGE_M), clampf(ball.z + way.y, -EDGE_M, EDGE_M), 1.0))
		_spawned += 1
		enemy.max_hp *= _tough
		enemy.hp = enemy.max_hp


# The sight goes straight to the machine: both robots aim equally well.
func _aim(at: Vector3) -> void:
	var line: Vector3 = at - _game.camera.aim_origin()
	_game.camera.yaw = atan2(-line.x, -line.z)
	_game.camera.pitch = atan2(line.y, line.slide(Vector3.UP).length())


func _steer(way: Vector3) -> void:
	var ahead: Vector3 = _game.ctx.aim_forward().slide(Vector3.UP).normalized()
	_source.hold["move"] = Vector2(way.dot(ahead.cross(Vector3.UP)), way.dot(ahead)).limit_length()


func _play(tick: int) -> float:
	var ball: Vector3 = _game.player.ball_position()
	var nearest: Node3D = null
	for enemy: Node3D in _living():
		if nearest == null or ball.distance_to(enemy.global_position) < ball.distance_to(nearest.global_position):
			nearest = enemy
	if nearest == null:
		return 0.0
	var to := (nearest.global_position - ball).slide(Vector3.UP)
	_aim(nearest.global_position)
	var way := to.normalized()
	if _tactic == "far":
		way = (way * clampf((to.length() - FAR_M) / 6.0, -1.0, 1.0) + way.cross(Vector3.UP)).normalized()
	# Away from the yard's edge.
	if maxf(absf(ball.x), absf(ball.z)) > EDGE_M:
		way = -ball.slide(Vector3.UP).normalized()
	var danger: Dictionary = _game.combat.near_miss.at_ball()
	if float(danger.get("run", 0.0)) < _ran:
		_sleeps = _rng.randf() < SLEEPS
	_ran = danger.get("run", 0.0)
	if not _sleeps and _ran >= float(LEAVES[_tactic]) and danger.get("dir", Vector3.ZERO) != Vector3.ZERO:
		way = danger["dir"]
		if _game.player.kit.aside.wait <= 0.0:
			_source.press["harpoon_pressed"] = _game.player.class_def.two_guns
	_steer(way)
	_source.hold["fire_held"] = true
	if tick % PRESS_EVERY == 0:
		_source.press["fire_pressed"] = true
	return to.length()


func _run() -> void:
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard: Node = Yard.hook(_game, "one_rivet", int(_rng.seed))
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	_game.player.source = _source
	_game.player.reset_to(_game.ctx.terrain.drop_point(0.0, -12.0, 1.0))
	_tally = NONE.duplicate(true)
	_game.run.set_max_hp(99999.0)
	_game.events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int) -> void: _count("kills"))
	_game.events.near_miss.connect(func(_kind: String, _at: Vector3) -> void: _count("near_misses"))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, _b: bool) -> void: _count("throws"))
	_game.events.dashed.connect(func(_way: Vector3) -> void: _count("sidesteps"))
	_game.events.enemy_struck.connect(func(_e: Node3D, kind: String, force: float) -> void:
		_tally["struck"][kind] = float(_tally["struck"].get(kind, 0.0)) + force
		if kind == "ram":
			_count("rams"))
	_game.events.player_hit.connect(func(amount: float, _source_of: String) -> void:
		_tally["damage"] += amount
		_count("hits"))
	# The park's own parts answer each shot with more damage than the shot does, whoever plays.
	_game.build.field_rig.take_out()
	for round_seed in _seeds:
		for tactic: String in LEAVES:
			await _round(tactic, _first + round_seed)
	quit()


func _round(tactic: String, seed_value: int) -> void:
	_tactic = tactic
	_rng.seed = seed_value
	_game.ctx.rng.seed = seed_value
	_spawned = 0
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.player.reset_to(_game.ctx.terrain.drop_point(0.0, -12.0, 1.0))
	_game.combat.two_guns.reset()
	for i in 30:
		await physics_frame
	_tally = NONE.duplicate(true)
	var loads: int = _game.combat.two_guns.loads
	var far := 0.0
	var fast := 0.0
	var ticks := int(_seconds * Engine.physics_ticks_per_second)
	for tick in ticks:
		_fill()
		far += _play(tick)
		fast += _game.player.planar_velocity().length()
		await physics_frame
	_tally["metres_off"] = snappedf(far / ticks, 0.1)
	_tally["mps"] = snappedf(fast / ticks, 0.1)
	_tally["loads"] = _game.combat.two_guns.loads - loads
	_tally["tactic"] = _tactic
	_tally["dial"] = ChallengeDials.f(TwoGuns.DIAL)
	_tally["seed"] = seed_value
	print("RIVET " + JSON.stringify(_tally))
