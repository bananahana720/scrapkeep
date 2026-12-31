# The ways into an attempt from a death, a boss and an arena: the rows, and the checks every row
# gets, live in band_lead_attempt_entry_test.gd.
extends "res://tests/band_lead_attempt_entry_test.gd"


func _rows() -> Array:
	return [
		{"way": "a stage retry after a death", "enter": _retry_after_death, "armour": HURT_ARMOUR},
		{"way": "the next world after a boss", "enter": _next_world, "armour": HURT_ARMOUR},
		{"way": "an arena entry", "enter": _arena_entry, "armour": HURT_ARMOUR},
		{"way": "an arena retry", "enter": _arena_retry, "armour": HURT_ARMOUR},
		{"way": "an arena retry after a death", "enter": _arena_retry_after_death, "armour": HURT_ARMOUR},
	]


func _suite() -> String:
	return "band_lead_attempt_entry_arena_test"


func _retry_after_death() -> Game:
	var game := _hurt_stage_two()
	game.events.player_died.emit()
	_settle(game)
	t.check("a stage retry after a death: the flow is out of play", game.flow.state_name() == "dead" and not game.flow.in_play(), game.flow.state_name())
	_pump(game, _phrase(game))
	game.flow.retry_stage()
	_settle(game)
	return game


# World 1's boss beaten at 20 and the next world entered at 20, after a 600 peak in Stage 1. The victory runs out with the music
# playing through it and the flow enters the next world's first stage, as play does.
func _next_world() -> Game:
	var game := _boot()
	_build_armour(game)
	game.run.mass = 150.0
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	game.run.mass = HURT
	_pump(game, _phrase(game))
	game.events.boss_defeated.emit()
	_settle(game)
	t.check("the next world after a boss: the flow is out of play", game.flow.state_name() == "victory" and not game.flow.in_play(), game.flow.state_name())
	# The beaten boss makes the ball heavy again (since 25 December 2026; warden_weight_test). This row is about a ball
	# that is hurt when the next world begins, so what the boss gave is taken off again.
	var _heavier := t.check("the next world after a boss: the beaten boss made the ball heavier", game.run.mass > HURT, "mass %.1f" % game.run.mass)
	game.run.mass = HURT
	var steps := 0
	while game.flow.state_name() == "victory" and steps < 200:
		game.flow.physics_step(0.1)
		_pump(game, 4410)
		steps += 1
	_settle(game)
	t.check("the next world after a boss: the flow enters the next world's first stage", game.run.stage == 3 and game.flow.in_play() and is_equal_approx(game.run.mass, HURT),
		"stage %d, flow %s, mass %.1f" % [game.run.stage, game.flow.state_name(), game.run.mass])
	return game


func _arena_entry() -> Game:
	var game := _hurt_stage_two()
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	return game


func _arena_retry() -> Game:
	var game := _hurt_stage_two()
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	game.run.mass = 100.0
	_pump(game, _phrase(game))
	game.flow.retry_stage()
	_settle(game)
	t.check("an arena retry: the run is back at its hurt arena entrance", game.flow.in_arena and is_equal_approx(game.run.mass, HURT),
		"in arena %s, mass %.1f" % [game.flow.in_arena, game.run.mass])
	return game


# The arena's attempt dies after it has gained scrap, and the death screen's music plays a phrase
# before the retry.
func _arena_retry_after_death() -> Game:
	var game := _hurt_stage_two()
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	game.run.mass = 100.0
	_pump(game, _phrase(game))
	game.events.player_died.emit()
	_settle(game)
	t.check("an arena retry after a death: the flow is out of play", game.flow.state_name() == "dead" and not game.flow.in_play(), game.flow.state_name())
	var audio = game.presentation.audio
	var heard_from: int = audio.engine.clock
	_pump(game, _phrase(game))
	t.check("an arena retry after a death: music plays on the death screen", audio.engine.clock - heard_from >= _phrase(game) and audio.engine.mode == audio.engine.DEAD,
		"%d frames, engine mode %d" % [audio.engine.clock - heard_from, audio.engine.mode])
	game.flow.retry_stage()
	_settle(game)
	t.check("an arena retry after a death: the run is back at its hurt arena entrance", game.flow.in_arena and is_equal_approx(game.run.mass, HURT),
		"in arena %s, mass %.1f" % [game.flow.in_arena, game.run.mass])
	return game
