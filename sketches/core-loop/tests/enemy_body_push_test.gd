extends SceneTree

# smoke: timeout=600s fixed-fps=90

# An enemy's solid body never pushes the ball harder than its hit asks for, whatever moved it: a
# lunge, a step up, a lift onto the ground, a leap. The physics engine reads one step of a body's
# movement as its speed, so each kind's real body is carried into the ball, set on it in a single
# step, and turned in a single step beside it. The speed the player brings stays theirs.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const LevelGround := preload("res://tests/support/level_ground.gd")
const T := preload("res://tests/support/t.gd")

const FAST := 25.0
# Faster than any walk, as a lunge or charge moves.
const CARRY := 36.0
const SLACK := 3.0

var _t := T.new("enemy_body_push_test")
var _game
var _spot := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _boot()
	for kind in Roster.ROWS.keys() + Rogue.ROWS.keys():
		await _kind(kind)
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 11
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for i in 3:
		await physics_frame
	_spot = LevelGround.near_spawn(_game.ctx.terrain)
	_game.player.reset_to(_spot)
	for i in 90:
		await physics_frame
	_spot = _game.player.shown_position()


# The ball at rest on level ground and one body of this kind well clear of it, moved only by us. The
# ball is immune to knocks, so a speed it gains comes from the body and not from an attack's push.
func _stage(kind: String) -> Node3D:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	_game.player.reset_to(_spot)
	_game.player.grant_immunity(30.0)
	var enemy = _game.combat.spawn_enemy(kind, _spot + Vector3(0.0, 2.0, 9.0))
	enemy.hp = 100000.0
	enemy.set_physics_process(false)
	for i in 30:
		await physics_frame
	return enemy


# The fastest the ball goes while the body does `move` on each tick.
func _fastest(enemy: Node3D, ticks: int, move: Callable) -> float:
	var fastest := 0.0
	for i in ticks:
		if is_instance_valid(enemy):
			move.call(i)
		await physics_frame
		fastest = maxf(fastest, _game.player.state.velocity.length())
	return fastest


func _carried(enemy: Node3D, from: Vector3) -> Callable:
	var step := (_spot - from) * Vector3(1.0, 0.0, 1.0)
	step = step.normalized() * CARRY / Engine.physics_ticks_per_second
	var reach := int(2.0 * from.distance_to(_spot) / step.length())
	return func(i: int):
		if i < reach:
			enemy.global_position = from + step * i


func _set_on(enemy: Node3D, from: Vector3, to: Vector3) -> Callable:
	return func(i: int):
		enemy.global_position = from if i < 8 else to


func _kind(kind: String) -> void:
	var ticks := 40
	var heading := Vector3(0.0, 0.0, 1.0)
	var rest := {}
	var rolling := {}
	for case in ["carried", "set beside", "lifted under"]:
		for speed in [0.0, FAST]:
			var enemy := await _stage(kind)
			if not is_instance_valid(enemy):
				_t.check("%s: stands on the test ground" % kind, false)
				return
			var half: float = enemy.get("half_height")
			var level := Vector3(_spot.x, _game.ctx.terrain.height(_spot.x, _spot.z) + half, _spot.z)
			var move: Callable
			if case == "carried":
				move = _carried(enemy, level + heading * 3.0)
			elif case == "set beside":
				move = _set_on(enemy, level + heading * 5.0, level + heading * 0.4)
			else:
				var under := level + heading * 0.4
				move = _set_on(enemy, under + Vector3.DOWN * 2.0, under)
			move.call(0)
			await physics_frame
			_game.player.reset_to(_spot)
			if speed > 0.0:
				_game.player.set_velocity_now(heading * speed)
			var got := await _fastest(enemy, ticks, move)
			if speed > 0.0:
				rolling[case] = got
			else:
				rest[case] = got
	# A body turned in one step: the far end of a wide part sweeps the whole turn at once.
	for off in [1.2, 2.2]:
		var enemy := await _stage(kind)
		var half: float = enemy.get("half_height")
		var beside: Vector3 = Vector3(_spot.x, _game.ctx.terrain.height(_spot.x, _spot.z) + half, _spot.z) + heading * off
		var fastest := 0.0
		for turn in [PI * 0.5, PI]:
			enemy.global_position = beside
			for i in 20:
				await physics_frame
			_game.player.set_velocity_now(Vector3.ZERO)
			await physics_frame
			var before: float = _game.player.state.velocity.length()
			enemy.rotate_y(turn)
			for i in 6:
				await physics_frame
				fastest = maxf(fastest, _game.player.state.velocity.length() - before)
		_t.check("%s turned %.1f m off: a resting ball takes no push from the body" % [kind, off], fastest <= SLACK, "%.1f m/s" % fastest)
	# A body beside the ball set 3 m on in one step, through where the ball is.
	var jumper := await _stage(kind)
	var tall: float = jumper.get("half_height")
	var level: Vector3 = Vector3(_spot.x, _game.ctx.terrain.height(_spot.x, _spot.z) + tall, _spot.z)
	jumper.global_position = level + heading * 1.6
	for i in 20:
		await physics_frame
	_game.player.set_velocity_now(Vector3.ZERO)
	await physics_frame
	var still: float = _game.player.state.velocity.length()
	jumper.global_position = level - heading * 1.4
	var thrown := 0.0
	for i in 6:
		await physics_frame
		thrown = maxf(thrown, _game.player.state.velocity.length() - still)
	_t.check("%s set 3 m on beside the ball: a resting ball takes no push from the body" % kind, thrown <= SLACK, "%.1f m/s" % thrown)
	for case in rest:
		_t.check("%s %s: a resting ball takes no push from the body" % [kind, case], rest[case] <= SLACK, "%.1f m/s" % rest[case])
		_t.check("%s %s: a ball at %.0f gains no speed from the body" % [kind, case, FAST], rolling[case] <= FAST + SLACK, "%.1f m/s" % rolling[case])
