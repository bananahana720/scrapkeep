# smoke: solo timeout=300s fixed-fps=360
extends SceneTree

# One of a pack drops every shell beside a rolling ball: rolling straight on, or on round the same circle, meets the
# blast and does not send the shell back, and turning the other way is free. The side is the one the ball turns to
# when it gets out of the pack's way.
# A ball that crawls cannot send a shell back: there it falls where the ball will be.
# --only=alone, mates, round or crawl runs one part.
# PLANT --plant-on-the-line -> [20 m/s, left: a ball that rolls on meets the blast]
# PLANT --plant-wrong-side -> [-6 m beside, mates right: the shell comes down on the side away from them]
# PLANT --plant-half-lead -> [crawling at 3 m/s: every shell falls on the ball]
# PLANT --plant-ignores-the-turn -> [round a circle at 20 m/s: every shell meets the ball]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const FROM_M := 85.0
const PAST_M := 60.0
const MATES_M := 10.0
const ANSWER_S := 0.5
const ANSWER_DEG := 25.0
const ROUND_M := 32.0
const ROUND_S := 14.0
const CRAWL_FROM_M := 24.0
const CRAWL_BESIDE_M := 12.0
const CRAWL_S := 14.0

var _t := T.new("lobber_beside_test")
var _game
var _yard
var _hurt := 0.0
var _begun := 0
var _ended := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	if _asked("alone"):
		await _open("one_lobber")
		for side in [-6.0, 6.0]:
			for pace in [10.0, 14.0, 20.0]:
				_begun += 1
				await _alone(side, pace)
		await _shut()
	if _asked("mates"):
		await _open("run_down")
		for x in [-6.0, 6.0]:
			for side in [-1.0, 1.0]:
				_begun += 1
				await _past_mates(x, side)
		await _shut()
	if _asked("round"):
		await _open("one_lobber")
		for pace in [14.0, 20.0]:
			_begun += 1
			await _round(pace)
		await _shut()
	if _asked("crawl"):
		await _open("one_lobber")
		for pace in [2.0, 3.0]:
			_begun += 1
			await _crawl(pace)
		await _shut()
	_t.check("every roll ran to its end", _begun > 0 and _begun == _ended, "%d of %d" % [_ended, _begun])
	quit(_t.verdict())


func _asked(part: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return arg.trim_prefix("--only=") == part
	return true


func _shut() -> void:
	_game.free()
	await process_frame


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
		_t.check(label + "so does the next one", absf(on[1].off - 3.0) < 0.5, "%.2f m" % on[1].off)
	elif pace == 10.0:
		_t.check(label + "so does the next one", false, "there was none")
	var away := await _roll(side, pace, true)
	_t.check(label + "turning the other way is free", not away.is_empty() and not away[0].met, "%s" % [away])
	_ended += 1


# Three mates stand still on one side of the ball's line, out of its way. The line is x metres from the lobber.
func _past_mates(x: float, side: float) -> void:
	var shells := await _roll(x, 20.0, false, side)
	var label := "%.0f m beside, mates %s: " % [x, "left" if side < 0.0 else "right"]
	_t.check(label + "it fires", not shells.is_empty(), "")
	if shells.is_empty():
		return
	_t.check(label + "the shell comes down on the side away from them", shells[0].right * shells[0].mate < 0.0,
		"shell %.1f m, nearest mate %.1f m" % [shells[0].right, shells[0].mate])
	_ended += 1


# Round the lobber on one circle, long enough for three throws.
func _round(pace: float) -> void:
	_yard.pack.clear()
	_game.flow.retry_stage()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	var hz := float(Engine.physics_ticks_per_second)
	var mid: Vector3 = _yard.pack[0].global_position + Vector3(0.0, 0.0, -ROUND_M - 12.0)
	var ball = _game.player
	ball.reset_to(_game.ctx.terrain.drop_point(mid.x + ROUND_M, mid.z, 1.0))
	var fell := []
	var fires := func(_origin: Vector3, landing: Vector3, flight: float) -> void:
		fell.append({"at": landing, "left": flight, "off": INF})
	_yard.pack[0].fired.connect(fires)
	for i in roundi(ROUND_S * hz):
		if T.plant_active("--plant-ignores-the-turn"):
			PackPressure.reset_for_tests()
		var out: Vector3 = ball.ball_position() - mid
		out.y = 0.0
		var way := out.normalized().cross(Vector3.UP) + out.normalized() * clampf((ROUND_M - out.length()) * 0.1, -0.2, 0.2)
		ball.set_velocity_now(way.normalized() * pace + Vector3.UP * ball.state.velocity.y)
		await physics_frame
		for shell in fell:
			shell.left -= 1.0 / hz
			if shell.left <= 0.0 and shell.off == INF:
				shell.off = Vector2(ball.ball_position().x - shell.at.x, ball.ball_position().z - shell.at.z).length()
	fell = fell.filter(func(shell): return shell.off != INF)
	print("lobber_beside: round a circle at %.0f m/s: %s" % [pace, fell.map(func(shell): return "%.2f m" % shell.off)])
	_t.check("round a circle at %.0f m/s: every shell meets the ball" % pace,
		fell.size() >= 2 and fell.all(func(shell): return shell.off < Projectile.BLAST_RADIUS), "%s" % [fell])
	_ended += 1


# Slowly past the lobber, no key held.
func _crawl(pace: float) -> void:
	_yard.pack.clear()
	_game.flow.retry_stage()
	while _yard.pack.is_empty():
		await physics_frame
	_game.run.set_max_hp(9999.0)
	var lobber: Node3D = _yard.pack[0]
	if T.plant_active("--plant-half-lead"):
		lobber.remove_meta(AttackBudget.PACK_META)
	var ball = _game.player
	ball.reset_to(_game.ctx.terrain.drop_point(lobber.global_position.x + CRAWL_BESIDE_M, lobber.global_position.z - CRAWL_FROM_M, 1.0))
	var hz := float(Engine.physics_ticks_per_second)
	var fell := []
	lobber.fired.connect(func(_origin: Vector3, landing: Vector3, flight: float): fell.append({"at": landing, "left": flight, "off": INF}))
	for i in roundi(CRAWL_S * hz):
		ball.set_velocity_now(Vector3.BACK * pace + Vector3.UP * ball.state.velocity.y)
		await physics_frame
		for shell in fell:
			shell.left -= 1.0 / hz
			if shell.left <= 0.0 and shell.off == INF:
				shell.off = Vector2(ball.ball_position().x - shell.at.x, ball.ball_position().z - shell.at.z).length()
		if fell.size() >= 2 and fell[1].off != INF:
			break
	fell = fell.filter(func(shell): return shell.off != INF)
	_t.check("crawling at %.0f m/s: every shell falls on the ball" % pace, fell.size() >= 2 and fell.all(func(shell): return shell.off < 1.0),
		"%s" % [fell.map(func(shell): return "%.2f m" % shell.off)])
	_ended += 1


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
	return shells.filter(func(shell): return shell.off != INF or shell.back)
