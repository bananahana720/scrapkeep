# smoke: solo timeout=300s fixed-fps=360
extends SceneTree

# One of a pack drops its shell beside a rolling ball: rolling straight on meets the blast and does not send the
# shell back, turning the other way is free, and the next throw falls where throws always fell. The side is the one
# the ball turns to when it gets out of the pack's way.
# PLANT --plant-on-the-line -> [20 m/s, left: a ball that rolls on meets the blast]
# PLANT --plant-wrong-side -> [-6 m beside, mates right: the shell comes down on the side away from them]
# PLANT --plant-every-throw -> [10 m/s, left: the next throw is an ordinary one]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const T := preload("res://tests/support/t.gd")

const FROM_M := 85.0
const PAST_M := 60.0
const MATES_M := 10.0
const ANSWER_S := 0.5
const ANSWER_DEG := 25.0

var _t := T.new("lobber_beside_test")
var _game
var _yard
var _hurt := 0.0
var _ended := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await _open("one_lobber")
	for side in [-6.0, 6.0]:
		for pace in [10.0, 14.0, 20.0]:
			await _alone(side, pace)
	_game.free()
	await process_frame
	await _open("run_down")
	for x in [-6.0, 6.0]:
		for side in [-1.0, 1.0]:
			await _past_mates(x, side)
	_t.eq("every roll ran to its end", _ended, 16)
	quit(_t.verdict())


func _open(row: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.YARD_TABLE
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	_yard = Yard.hook(_game, row)
	_game.player.source = Intent.Scripted.new()
	_game.events.player_hit.connect(func(amount, _source): _hurt += amount)


func _alone(side: float, pace: float) -> void:
	var label := "%.0f m/s, %s: " % [pace, "left" if side < 0.0 else "right"]
	var on := await _roll(side, pace, false)
	_t.check(label + "it fires", not on.is_empty(), "")
	if on.is_empty():
		return
	_t.check(label + "the shell comes down about 3 m beside the ball", absf(on[0].off - 3.0) < 0.5, "%.2f m" % on[0].off)
	_t.check(label + "a ball that rolls on meets the blast", on[0].met, "")
	_t.check(label + "and does not send it back", not on[0].back, "")
	if on.size() > 1:
		_t.check(label + "the next throw is an ordinary one", on[1].off > Projectile.BLAST_RADIUS, "%.2f m" % on[1].off)
	elif pace == 10.0:
		_t.check(label + "the next throw is an ordinary one", false, "there was none")
	var away := await _roll(side, pace, true)
	_t.check(label + "turning the other way is free", not away.is_empty() and not away[0].met, "%s" % [away])


# Three mates stand still on one side of the ball's line, out of its way. The line is x metres from the lobber.
func _past_mates(x: float, side: float) -> void:
	var shells := await _roll(x, 20.0, false, side)
	var label := "%.0f m beside, mates %s: " % [x, "left" if side < 0.0 else "right"]
	_t.check(label + "it fires", not shells.is_empty(), "")
	if shells.is_empty():
		return
	_t.check(label + "the shell comes down on the side away from them", shells[0].right * shells[0].mate < 0.0,
		"shell %.1f m, nearest mate %.1f m" % [shells[0].right, shells[0].mate])


# Along z past the pack. Hands back each shell: how far from the ball it came down, on which side, and what came of it.
func _roll(beside: float, pace: float, answers: bool, mates := 0.0) -> Array:
	_yard.pack.clear()
	_game.flow.retry_stage()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	var hz := float(Engine.physics_ticks_per_second)
	var lobber: Node3D = _yard.pack[0]
	for enemy in _yard.pack:
		if enemy.kind == "lobber":
			lobber = enemy
	while not lobber.is_on_floor():
		await physics_frame
	var others: Array = _yard.pack.filter(func(enemy): return enemy != lobber)
	for enemy in others:
		enemy.set_physics_process(false)
		enemy.global_position.x = lobber.global_position.x + beside + mates * MATES_M
	var mid := Vector2(lobber.global_position.x, lobber.global_position.z)
	if T.plant_active("--plant-on-the-line"):
		lobber.beside = 0.0
	if T.plant_active("--plant-wrong-side"):
		lobber.beside = -lobber.beside
	var ball = _game.player
	ball.reset_to(_game.ctx.terrain.drop_point(mid.x + beside, mid.y - FROM_M, 1.0))
	var heading := Vector3.BACK
	var shells := []
	var turn_in := [INF]
	var fires := func(_origin: Vector3, landing: Vector3, flight: float) -> void:
		var at: Vector3 = ball.ball_position()
		var near: Node3D = null
		for enemy in others:
			if near == null or enemy.global_position.distance_to(at) < near.global_position.distance_to(at):
				near = enemy
		shells.append({"at": landing, "left": flight, "off": INF, "hurt": -_hurt, "met": false, "back": false, "right": landing.x - at.x,
			"mate": near.global_position.x - at.x if near != null else 0.0})
		turn_in[0] = minf(turn_in[0], ANSWER_S)
	lobber.fired.connect(fires)
	var seen := {}
	while ball.ball_position().z - mid.y < PAST_M:
		if answers:
			turn_in[0] -= 1.0 / hz
			if turn_in[0] <= 0.0:
				turn_in[0] = INF
				heading = heading.rotated(Vector3.UP, -signf(shells[0].right) * deg_to_rad(ANSWER_DEG))
				answers = false
		var v := heading * pace
		ball.set_velocity_now(Vector3(v.x, ball.state.velocity.y, v.z))
		await physics_frame
		if T.plant_active("--plant-every-throw"):
			lobber.beside_last = false
		for shell in get_nodes_in_group("enemy_shot"):
			if shell.returned and not shells.is_empty():
				shells[-1].back = true
			elif not shells.is_empty() and not seen.has(shell.get_instance_id()):
				seen[shell.get_instance_id()] = true
				var entry: Dictionary = shells[-1]
				shell.exploded.connect(func(at: Vector3, _radius: float, hit: bool):
					entry.met = hit
					entry.burst = at
					entry.ball = ball.ball_position())
		for shell in shells:
			shell.left -= 1.0 / hz
			if shell.off == INF and shell.left <= -2.0 / hz:
				shell.off = Vector2(ball.ball_position().x - shell.at.x, ball.ball_position().z - shell.at.z).length()
				shell.hurt += _hurt
		if not is_instance_valid(lobber) or lobber.is_dead() or shells.size() > 1 and shells[1].off != INF:
			break
	print("lobber_beside: ball %.0f m beside at %.0f m/s: %s" % [beside, pace, shells])
	_ended += 1
	return shells.filter(func(shell): return shell.off != INF or shell.back)
