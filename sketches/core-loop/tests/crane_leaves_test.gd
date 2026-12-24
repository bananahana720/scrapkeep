extends SceneTree

const Game := preload("res://src/game.gd")
const Scrap := preload("res://src/combat/rival_scrap.gd")

# The gate crane (combat/rogue_fisher.gd) on its way out of its first meeting. From where it came down it holds
# its name and mark (ui/boss_plate.gd) until it is gone. The blow that brings it to half tears a piece off, and it
# leaves on ahead of a rolling ball. One that goes before it is beaten loses nothing and goes from the ball.
# Plants, each a change to the source that turns it red: holds_its_plate() answers false; _leave_spot() goes
# straight away from the ball whether beaten or not, or on ahead whether beaten or not.

var failures := 0
var game
var at := Vector3.ZERO


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	_holds_its_plate()
	_wins_the_round()
	_gets_away()
	print("crane_leaves_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _crane() -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({})
	return rogue


func _ball_at(rogue: Node3D, metres: float) -> void:
	var spot := rogue.global_position + Vector3(metres, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.05), Vector3.ZERO)


# Its name and mark: from where it came down until it is gone.
func _holds_its_plate() -> void:
	var step := 1.0 / Engine.physics_ticks_per_second
	var rogue := _crane()
	_check(not rogue.holds_its_plate(), "(control) before it has come down it has no plate to hold")
	rogue.started = true
	_ball_at(rogue, 24.0)
	for i in 10 * Engine.physics_ticks_per_second:
		rogue.step_sim(step)
		if rogue.has_arrived:
			break
	_check(rogue.has_arrived and rogue.holds_its_plate(), "come down, it holds its plate")
	rogue.break_off()
	_check(rogue.leaving and rogue.holds_its_plate() and not rogue.in_the_fight(), "it holds it on its way out, where the fight is over")
	rogue.free()


# The blow that brings its health to half in its first meeting: a piece comes off it as with any good ram, and it is
# gone a moment later, on ahead of a rolling ball.
func _wins_the_round() -> void:
	var step := 1.0 / Engine.physics_ticks_per_second
	for way: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		var rogue := _crane()
		rogue.started = true
		_ball_at(rogue, 24.0)
		for i in 10 * Engine.physics_ticks_per_second:
			rogue.step_sim(step)
			if rogue.has_arrived:
				break
		rogue.take_damage(rogue.hp - rogue.max_hp * rogue.LEAVE_AT - 1.0)
		_check(not rogue.leaving, "(control) just above half it is still there")
		var beside: Vector3 = rogue.global_position + Vector3(4.0, 0.0, 0.0)
		game.player.reset_to(game.ctx.terrain.drop_point(beside.x, beside.z, 1.05), way * 22.0)
		rogue.judge_afresh()
		var pieces: int = rogue.pieces_left()
		var torn := _torn().size()
		game.ctx.spawner.strike(rogue, "ram", 22.0)
		_check(rogue.leaving and rogue.pieces_left() == pieces - 1 and _torn().size() == torn + 1,
			"the blow that brings it to half tears a piece off, and it leaves (%d to %d)" % [pieces, rogue.pieces_left()])
		var from: Vector3 = rogue.global_position
		var waited := 0.0
		while rogue.global_position.distance_to(from) < 8.0 and waited < 5.0:
			rogue.step_sim(step)
			waited += step
		var gone: Vector3 = rogue.global_position - from
		_check(waited < 2.5, "8 m on its way %.2f s after that blow" % waited)
		_check(gone.dot(way) > 0.0, "it goes on the way the ball rolls, not back (%s for a ball rolling %s)" % [gone.normalized(), way])
		rogue.free()


# It breaks off with its bar not empty: the two ways out look different.
func _gets_away() -> void:
	var step := 1.0 / Engine.physics_ticks_per_second
	var rogue := _crane()
	rogue.started = true
	_ball_at(rogue, 24.0)
	for i in 10 * Engine.physics_ticks_per_second:
		rogue.step_sim(step)
		if rogue.has_arrived:
			break
	var beside: Vector3 = rogue.global_position + Vector3(4.0, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(beside.x, beside.z, 1.05), Vector3.BACK * 22.0)
	var pieces: int = rogue.pieces_left()
	var torn := _torn().size()
	var from: Vector3 = rogue.global_position
	var away: Vector3 = from - game.player.shown_position()
	rogue.break_off()
	var waited := 0.0
	while rogue.global_position.distance_to(from) < 8.0 and waited < 5.0:
		rogue.step_sim(step)
		waited += step
	var gone: Vector3 = rogue.global_position - from
	_check(rogue.pieces_left() == pieces and _torn().size() == torn, "gone before it is beaten, it loses nothing")
	_check(Vector2(gone.x, gone.z).dot(Vector2(away.x, away.z)) > 0.0, "and goes away from the ball (%s, the ball lay %s of it)" % [gone.normalized(), -away.normalized()])
	rogue.free()


func _torn() -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.get_script() == Scrap)
