extends SceneTree
# smoke: solo timeout=600s fixed-fps=60
# The drones of a swarm are harmless to touch. While they form up, fly to their post and come down they go round a ball
# that stands: it is not pushed by them, and only the written shove of a dive moves it. A ball that rolls through them
# keeps its speed, and at ram speed it strikes them. At 60, 90 and 120 Hz.
# A swarm that hunts the ball does the same as one that guards a post.
# PLANT --plant-straight -> [a guard's drones do not push a ball that stands at their post]
# PLANT --plant-waits -> [a guard's drones do not push a ball that stands at their post]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Remnant := preload("res://src/combat/swarm_remnant.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
# A level place in the first park, wide enough for a roll. On a slope the ball leaves by itself.
const LEVEL := Vector2(18.0, 112.0)
const RATES := [60, 90, 120]
# What the ground and its slope may change in one moment, in m/s.
const SPARE := 1.0
const MOMENT := 0.2
# Further off than this it is put back.
const LEFT_M := 1.5
const SLOW := 3.0
const ROLL_FROM_M := 3.0
const ROLL_EVERY_S := 1.5
const WATCH_S := 9.0
# Which way from the ball its post lies, in turns, how far, in m, and how fast it rolls, in m/s. In the last two the ball
# is among them and rolls onto the nearest one, again and again.
const POSTS := [[0.0, 6.0, 0.0], [0.24, 7.0, 0.0], [0.48, 8.0, 0.0], [0.334, 0.8, SLOW], [0.167, 0.4, SLOW]]
const ROLLS := 9.0
const RAMS := 20.0

var _t := T.new("swarm_gives_way_test")
var _game
var _home := Vector3.ZERO
var _awake := Intent.Scripted.new()
var _dived := false
var _strikes := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# As a drone was before: it flies straight on, whatever is in its way.
	if T.plant_active("--plant-straight"):
		_plant("velocity = _round_the_ball(velocity)", "pass")
	# It backs away from a ball that rolls onto it no faster than from one that lies there.
	if T.plant_active("--plant-waits"):
		_plant("minf(target.planar_velocity().dot(way), 0.0)", "0.0")
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = _awake
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(1.0e7)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.events.enemy_struck.connect(func(enemy, kind: String, _force: float): _strikes += int(kind == "ram" and enemy is Remnant))
	for i in 60:
		await physics_frame
	# The test takes the Warden away, which counts as a won fight, and after one no blow lands.
	_game.run.won_hook = Callable()
	_game.run.ride_out_hook = Callable()
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	_home = _game.ctx.terrain.drop_point(LEVEL.x, LEVEL.y, 1.05)
	var before := Engine.physics_ticks_per_second
	# With the Warden gone the gates stand, and nobody strikes there until the player has struck a machine.
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	for i in 2 * before:
		await physics_frame
	var struck = _game.combat.spawn_enemy("plated_brute", _home + Vector3(-12.0, 1.0, 0.0))
	_game.combat.strike(struck, "ram", 1.0)
	await physics_frame
	struck.free()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _stands(hz, false)
		await _stands(hz, true)
		await _rolls(hz)
	Engine.physics_ticks_per_second = before
	_game.free()
	quit(_t.verdict())


func _plant(line: String, fault: String) -> void:
	var script: GDScript = Remnant
	var planted := script.source_code.replace(line, fault)
	_t.check("the fault is planted", planted != script.source_code)
	script.source_code = planted
	script.reload()


# A guard round a post near the ball: the ball stands where its middle wants to be.
func _guard(way: Vector3, off: float, hunts := false):
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	AttackBudget.reset_tree(self)
	_game.player.reset_to(_home)
	_game.ctx.calm = false
	# With the Warden gone the park carries a ball whose player lets go for long to the gates. A touch of the brake keeps it here.
	_awake.press = {"brake_held": true}
	# Whoever comes into a park has some seconds without a blow. Here the dives are wanted at once.
	AttackBudget.end_peace()
	var post := _home - way * off
	var from: Vector3 = post - way * Swarm.GUARD_RADIUS
	var start: Vector3 = _game.ctx.terrain.drop_point(from.x, from.z, 1.0)
	var fleet = _game.combat.fleet
	var swarm = fleet.spawn_formation(Swarm.new(fleet), start) if hunts else fleet.spawn_guard(post, start)
	for drone in swarm.alive():
		drone.hit_player.connect(func(_amount: float, _shove: Vector3): _dived = true)
	return swarm


func _stands(hz: int, hunts: bool) -> void:
	var player: PlayerBall = _game.player
	var who := "a hunting swarm's" if hunts else "a guard's"
	var most := 0.0
	var told := ""
	var near := 0
	var dives := 0
	var shoved := 0.0
	# One that hunts brings its middle to the ball by itself.
	for turn in 3 if hunts else POSTS.size():
		var swarm = _guard(Vector3.FORWARD.rotated(Vector3.UP, POSTS[turn][0] * TAU), POSTS[turn][1], hunts)
		_dived = false
		# How it moved over the last MOMENT, so that pushes of several drones shortly after each other add up.
		var past: Array[Vector3] = [Vector3.ZERO]
		var roll := 0.0 if hunts else float(POSTS[turn][2])
		var struck := -1
		for i in int(WATCH_S * hz):
			await physics_frame
			_game.run.hp = _game.run.max_hp
			var now: Vector3 = player.state.velocity
			near = maxi(near, swarm.alive().filter(func(drone) -> bool: return drone.global_position.distance_to(player.ball_position()) < 2.6).size())
			if _dived:
				_dived = false
				dives += 1
				# Its shove comes within the next steps.
				struck = i + int((MOMENT + 0.1) * hz)
			var pushed := (now - past[0]).slide(Vector3.UP).length()
			if i <= struck:
				shoved = maxf(shoved, pushed)
			elif pushed > most:
				most = pushed
				told = "turn %d at %.2f s, %s" % [turn, float(i) / hz, ["forming", "locked", "diving", "scattered"][swarm.state]]
			# A dive sets it rolling. Put back, it is there for the next one, and falls off no edge.
			if i > struck and (i % int(ROLL_EVERY_S * hz) == 0 if roll > 0.0 else player.ball_position().distance_to(_home) > LEFT_M):
				var way := _to_the_nearest(swarm)
				past = [way.limit_length(roll)]
				player.reset_to(_home + way - way.limit_length(ROLL_FROM_M) if roll > 0.0 else _home, past[0])
				continue
			past.append(now)
			if past.size() > int(MOMENT * hz):
				past.pop_front()
	_t.check("%d Hz: %s drones do not push a ball that stands%s" % [hz, who, "" if hunts else " at their post"], most <= Remnant.DIVE_SHOVE, "%.1f m/s in one moment, %s" % [most, told])
	_t.check("%d Hz: a dive of %s drones shoves the ball as written, however many land" % [hz, who], shoved > 0.0 and shoved <= Remnant.DIVE_SHOVE + SPARE, "%.1f m/s in one moment" % shoved)
	_t.check("%d Hz: %s drones came to it, and their dive still lands" % [hz, who], near >= 1 and dives >= 1, "%d at the ball at once, %d dives landed" % [near, dives])


func _to_the_nearest(swarm: Swarm) -> Vector3:
	var way := Vector3.INF
	for drone: Remnant in swarm.alive():
		var to := (drone.global_position - _home).slide(Vector3.UP)
		if to.length() < way.length():
			way = to
	return way if way.is_finite() else Vector3.ZERO


func _rolls(hz: int) -> void:
	for speed: float in [ROLLS, RAMS]:
		var swarm = _guard(Vector3.FORWARD, 20.0)
		for i in hz:
			await physics_frame
		var middle: Vector3 = swarm.centre
		var way := (middle - _home).slide(Vector3.UP).normalized()
		var from: Vector3 = _game.ctx.terrain.drop_point(middle.x - way.x * 7.0, middle.z - way.z * 7.0, 1.05)
		_strikes = 0
		_game.player.reset_to(from, way * speed)
		var least := INF
		for i in int(12.0 / speed * hz):
			await physics_frame
			least = minf(least, _game.player.planar_velocity().length())
		_t.check("%d Hz: a ball that rolls through at %.0f m/s keeps its speed, rams drones and scatters the rack" % [hz, speed],
			least >= speed * 0.95 and _strikes >= 3 and swarm.scatters == 1, "never under %.1f m/s, %d rams" % [least, _strikes])
