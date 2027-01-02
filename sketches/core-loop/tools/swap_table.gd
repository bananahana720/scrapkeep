extends SceneTree

# The swap test: every way to play, with every pilot, against the same crowd. A pilot is their own when their own way
# suits them best. One process plays one pilot with one way; scripts/swap-table.mjs plays them all and prints the table.
# Use: godot --headless --fixed-fps 90 --path sketches/core-loop -s res://tools/swap_table.gd -- --yard=one_chaser
#   --pilot=demolitions_caster --way=dive --seeds=1,2,3 --seconds=40 [--set=stoop:on,stoop_button:1] [--trace=<file>]
# With --park instead of --yard the crowd comes in the first park, among its slopes and walls.
# Every way plays the keys alone, through the same source as a player, and turns the camera to look.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameContext := preload("res://src/core/context.gd")
const Combat := preload("res://src/combat/combat.gd")
const Flow := preload("res://src/core/flow.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const WAYS := ["ram", "kite", "dive", "burst"]
const CROWD := ["chaser", "chaser", "chaser", "chaser", "chaser", "chaser", "chaser", "chaser", "lobber", "lobber"]
const LEAST := 5
const RING_M := 30.0
const KITE_NEAR := 16.0
const KITE_FAR := 26.0
const HEALTH := 99999.0

var _game: Game
var _rng := RandomNumberGenerator.new()
var _way := "ram"
var _kills := 0
var _hurt := 0.0
var _hits := 0
var _slams := 0
var _phase := ""
var _phase_s := 0.0
var _side := 1.0
var _trace: FileAccess
var _start := Vector3.ZERO
var _park := false


func _arg(flag: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % flag):
			return arg.trim_prefix("--%s=" % flag)
	return fallback


func _initialize() -> void:
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	_park = "--park" in OS.get_cmdline_user_args()
	if _park:
		_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	if _park:
		await _enter_park()
	else:
		await _enter_yard()
	_way = _arg("way", "ram")
	assert(_way in WAYS)
	var pilot := _arg("pilot", "demolitions_caster")
	var ctx: GameContext = _game.ctx
	var player := ctx.player
	var dials := ctx.tuning
	player.fit_class(ClassDef.by_id(pilot))
	player.source = Intent.Scripted.new()
	for pair in _arg("set", "").split(",", false):
		var words := pair.split(":")
		if words[1].is_valid_float():
			dials.set_value(words[0], float(words[1]))
		else:
			var known := dials.set_option(words[0], words[1])
			assert(known, "no such dial or word: " + pair)
	ctx.run.set_max_hp(HEALTH)
	var _a := ctx.events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int) -> void: _kills += 1)
	var _b := ctx.events.player_hit.connect(func(amount: float, _source: String) -> void:
		_hurt += amount
		_hits += 1)
	var _c := ctx.events.slammed.connect(func(_at: Vector3, _strength: float, _flat: float) -> void: _slams += 1)
	if _arg("trace", "") != "":
		_trace = FileAccess.open(_arg("trace", ""), FileAccess.WRITE)
		var _wrote := _trace.store_line("seed,t,x,y,z,nearest_m,fire,hurt,kills")
	for word in _arg("seeds", "1").split(","):
		await _play(int(word), float(_arg("seconds", "40")))
	print("swap done")
	quit(0)


func _enter_yard() -> void:
	var yard: Yard = null
	while yard == null:
		await physics_frame
		yard = Yard.open(_game) as Yard
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	_start = _spot(0.0, 0.0, 1.05)


func _enter_park() -> void:
	while _game.flow == null:
		await physics_frame
	_game.bot_driven = true
	_game.ctx.calm = true
	var flow: Flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	var landed := 0
	while landed < 30:
		await physics_frame
		landed = landed + 1 if _ball().state.grounded else 0
	_start = _ball().ball_position()


func _ball() -> PlayerBall:
	return _game.player


func _spot(x: float, z: float, clearance: float) -> Vector3:
	var ctx: GameContext = _game.ctx
	return ctx.terrain.call("drop_point", x, z, clearance)


func _machines() -> Array[Node3D]:
	var alive: Array[Node3D] = []
	for machine: Node3D in get_nodes_in_group("enemy"):
		if not machine.is_queued_for_deletion() and not machine.call("is_dead"):
			alive.append(machine)
	return alive


func _send(count: int) -> void:
	var ball := _ball().ball_position()
	var combat: Combat = _game.combat
	var turn := _rng.randf() * TAU
	for i in count:
		var spread := Vector2.from_angle(turn + _rng.randf_range(-0.5, 0.5)) * (RING_M + _rng.randf_range(-6.0, 6.0))
		var x := ball.x + spread.x if _park else clampf(ball.x + spread.x, -60.0, 60.0)
		var z := ball.z + spread.y if _park else clampf(ball.z + spread.y, -60.0, 60.0)
		var kind: String = CROWD[i % CROWD.size()]
		var _sent := combat.spawn_enemy(kind, _spot(x, z, 1.2))


func _play(seed_value: int, seconds: float) -> void:
	var player: PlayerBall = _game.player
	_rng.seed = seed_value
	_game.ctx.rng.seed = seed_value
	_game.ctx.calm = true
	for enemy: Node3D in get_nodes_in_group("enemy"):
		enemy.queue_free()
	player.reset_to(_start, Vector3.ZERO)
	_game.run.hp = HEALTH
	await create_timer(0.3, true, true).timeout
	_game.ctx.calm = false
	_kills = 0
	_hurt = 0.0
	_hits = 0
	_slams = 0
	_phase = ""
	_send(CROWD.size())
	var hz := Engine.physics_ticks_per_second
	var dt := 1.0 / hz
	var speed := 0.0
	var air := 0.0
	var near_s := 0.0
	var gaps := 0.0
	var was_diving := false
	var hung := 0.0
	var hangs := 0
	var was_hanging := false
	var dives := 0
	var hits_before: int = player.kit.stoop.hits
	var top := 0.0
	var ticks := roundi(seconds * hz)
	for tick in ticks:
		var machines := _machines()
		if machines.size() < LEAST:
			_send(CROWD.size() - machines.size())
			machines = _machines()
		_hand(machines, dt)
		await physics_frame
		var at: Vector3 = player.ball_position()
		var flat: float = player.planar_velocity().length()
		var gap := _gap(at, machines)
		speed += flat
		top = maxf(top, flat)
		gaps += gap
		air += 0.0 if player.state.grounded else dt
		near_s += dt if gap < 8.0 else 0.0
		var stoop := player.kit.stoop
		if stoop.hanging:
			hung += dt
		if stoop.hanging and not was_hanging:
			hangs += 1
		was_hanging = stoop.hanging
		if was_diving and not stoop.diving:
			dives += 1
		was_diving = stoop.diving
		if _trace != null and tick % 9 == 0:
			var _wrote := _trace.store_line("%d,%.1f,%.1f,%.1f,%.1f,%.1f,%d,%.0f,%d" % [seed_value, tick * dt, at.x, at.y, at.z, gap, int(player.intent.fire_held), _hurt, _kills])
	print("swap | %s" % JSON.stringify({"pilot": _arg("pilot", "demolitions_caster"), "way": _way, "seed": seed_value, "kills": _kills, "hurt": roundi(_hurt),
		"hits": _hits, "speed": snappedf(speed / ticks, 0.1), "air": snappedf(air / seconds, 0.01), "close": snappedf(near_s / seconds, 0.01),
		"gap": snappedf(gaps / ticks, 0.1), "slams": _slams, "hangs": hangs, "hung_s": snappedf(hung, 0.1), "dives": dives, "dives_hit": player.kit.stoop.hits - hits_before, "top": snappedf(top, 0.1)}))


func _gap(at: Vector3, machines: Array[Node3D]) -> float:
	var best := 99.0
	for machine in machines:
		if not is_instance_valid(machine):
			continue
		best = minf(best, at.distance_to(machine.global_position))
	return best


# The machine with the most others close by, near ones first.
func _thickest(at: Vector3, machines: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var most := -INF
	for machine in machines:
		var score: float = -at.distance_to(machine.global_position) * 0.12
		for other in machines:
			if other.global_position.distance_to(machine.global_position) < 8.0:
				score += 1.0
		if score > most:
			most = score
			best = machine
	return best


func _look_at(point: Vector3) -> void:
	var camera: ChaseCamera = _game.camera
	var to: Vector3 = point - camera.aim_origin()
	if Vector2(to.x, to.z).length() > 0.3:
		camera.yaw = atan2(-to.x, -to.z)
	camera.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.3, 0.4)


func _hand(machines: Array[Node3D], dt: float) -> void:
	var player: PlayerBall = _game.player
	var source: Intent.Scripted = player.source
	source.hold = {"move": Vector2(0.0, 1.0)}
	source.press = {}
	if machines.is_empty():
		return
	var at: Vector3 = player.ball_position()
	var target := _thickest(at, machines)
	var to: Vector3 = target.global_position - at
	var flat := Vector2(to.x, to.z).length()
	_phase_s += dt
	_look_at(target.global_position)
	match _way:
		"ram":
			if flat > 12.0 and flat < 30.0 and player.verb_ready("boost"):
				source.press["shift_pressed"] = true
		"kite":
			_fire(source)
			var gap := _gap(at, machines)
			if _phase_s > 3.0:
				_phase_s = 0.0
				_side = -_side if _rng.randf() < 0.4 else _side
			source.hold["move"] = Vector2(_side, -1.0 if gap < KITE_NEAR else (1.0 if flat > KITE_FAR else 0.0)).normalized()
			if gap < 8.0 and player.verb_ready("boost"):
				source.press["shift_pressed"] = true
		"dive":
			_dive_hand(source, target, flat)
		"burst":
			_burst_hand(source, flat)


# A trigger pulled as a hand does it: held, and let go for a moment twice a second, so charged shots leave too.
func _fire(source: Intent.Scripted) -> void:
	var beat := fmod(_phase_s, 0.7)
	source.hold["fire_held"] = beat < 0.62
	if beat < 0.012:
		source.press["fire_pressed"] = true
	elif beat >= 0.62 and beat < 0.632:
		source.press["fire_released"] = true


func _dive_hand(source: Intent.Scripted, target: Node3D, flat: float) -> void:
	var player: PlayerBall = _game.player
	var stoop := player.kit.stoop
	if not stoop.on:
		# Everybody else: jump, sail if there is a sail, and slam from above.
		if player.state.grounded and flat < 26.0 and flat > 6.0 and player.planar_velocity().length() > 8.0:
			source.press["jump_pressed"] = true
		elif not player.state.grounded and player.state.velocity.y < 2.0 and player.state.air_actions > 0 and flat > 7.0:
			source.press["jump_pressed"] = true
		elif not player.state.grounded:
			source.hold["jump_held"] = flat > 5.0
			source.hold["brake_held"] = flat <= 5.0
		return
	if stoop.diving:
		return
	var key := "harpoon_held" if stoop.own_button else "jump_held"
	if player.state.grounded:
		if flat < 32.0 and player.planar_velocity().length() > 8.0:
			source.hold[key] = true
			if not stoop.own_button:
				source.press["jump_pressed"] = true
		return
	source.hold[key] = true
	var high: float = player.ball_position().y - target.global_position.y
	if stoop.hanging and high > 7.0 and flat < 22.0:
		source.press["fire_pressed"] = true


# In, one blow in the middle of them, and out again.
func _burst_hand(source: Intent.Scripted, flat: float) -> void:
	var player: PlayerBall = _game.player
	if _phase == "out":
		source.hold["move"] = Vector2(0.3, -1.0).normalized()
		if player.verb_ready("boost"):
			source.press["shift_pressed"] = true
		if _phase_s > 2.0:
			_phase = ""
		return
	if flat < 26.0 and flat > 10.0 and player.verb_ready("boost"):
		source.press["shift_pressed"] = true
	if flat < 11.0 and player.state.grounded:
		source.press["jump_pressed"] = true
	elif not player.state.grounded:
		source.hold["brake_held"] = true
		_phase = "down"
	elif _phase == "down":
		source.press["special_pressed"] = true
		_phase = "out"
		_phase_s = 0.0
