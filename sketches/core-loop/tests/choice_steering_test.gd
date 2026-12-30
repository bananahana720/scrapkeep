extends "res://tests/support/choice_play.gd"
# smoke: timeout=600s fixed-fps=60
# PLANT --plant-blind -> [no card opens in a hard turn at 60 Hz], [no card opens in a hard turn at 90 Hz], [no card opens in a hard turn at 120 Hz], [behind the boss no card opens in a hard turn at 60 Hz], [behind the boss no card opens in a hard turn at 90 Hz], [behind the boss no card opens in a hard turn at 120 Hz], [who turns on and on rides on without a card at 60 Hz], [who turns on and on rides on without a card at 90 Hz], [who turns on and on rides on without a card at 120 Hz]

# A choice never opens while the ball is steered hard, in a park and behind a fallen boss. It comes as soon as the ball
# goes straight again. Who turns on and on behind the boss is not kept there: the ride begins and the turn stays owed.
# --plant-blind leaves the hard turn out of the rule.
#
# Evidence limit: the course of the ball is set by the test, tick by tick. No human play.

const TURN_DEG_S := 60.0
const LEAN_DEG_S := 12.0
const TURNS_S := 6.0
const SOON_S := 2.0


class Blind extends "res://src/core/choice_wait.gd":
	func steered_hard() -> bool:
		return false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _open_game("choice_steering_test")
	if T.plant_active("--plant-blind"):
		_game.flow.choice_wait = Blind.new()
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _in_a_park(hz)
		await _behind_the_boss(hz)
		await _on_and_on(hz)
	Engine.physics_ticks_per_second = usual
	_close_game()
	quit(_t.verdict())


# The ball goes on at its speed while its course turns.
func _turn(deg_s: float, seconds: float, done: Callable) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return
		var by := deg_to_rad(deg_s) / Engine.physics_ticks_per_second
		_game.player.set_velocity_now(_game.player.planar_velocity().rotated(Vector3.UP, by), "test")
		await _tick()


func _in_a_park(hz: int) -> void:
	await _new_run(SABLE)
	await _cross()
	await _arrive()
	await _turn(TURN_DEG_S, ChoiceWait.STEERED_S + TURNS_S, _card_open)
	_t.check("no card opens in a hard turn at %d Hz" % hz, not _card_open() and _game.player.tree.pending() and _steered > ChoiceWait.STEERED_S + 1.0,
		"open %s, %.1f s of steering" % [_card_open(), _steered])
	var before := _steered
	await _turn(LEAN_DEG_S, COMES_WITHIN_S, _card_open)
	_t.check("it opens soon after, on a gentle bend, at %d Hz" % hz, _card_open() and _steered - before <= SOON_S, "open %s after %.2f s" % [_card_open(), _steered - before])
	if _card_open():
		_take_card()


func _to_the_boss() -> void:
	await _new_run(SABLE)
	_game.flow.enter_stage(2, CROSSING, false)
	await _arrive()
	await _play(1.0)
	_fell_boss()


func _behind_the_boss(hz: int) -> void:
	await _to_the_boss()
	var page := [0.0]
	# Until the page of the won world has gone, and a little longer.
	await _turn(TURN_DEG_S, COMES_WITHIN_S, func():
		if _game.screens.visible:
			page[0] = 1.0
		elif page[0] > 0.0:
			page[0] += 1.0 / hz
		return _card_open() or _game.run.stage != 2 or page[0] > 1.0 + SOON_S)
	_t.check("behind the boss no card opens in a hard turn at %d Hz" % hz, not _card_open() and _game.run.stage == 2 and page[0] > 1.0, "open %s, park %d, %.1f s after the page" % [_card_open(), _game.run.stage, page[0] - 1.0])
	await _play(SOON_S, _card_open)
	_t.check("behind the boss it opens once the ball goes straight at %d Hz" % hz, _card_open() and _game.flow.state_name() == "victory", "open %s, %s" % [_card_open(), _game.flow.state_name()])
	if _card_open():
		_take_card()
		await _play(COMES_WITHIN_S, func(): return _game.run.stage != 2)


func _on_and_on(hz: int) -> void:
	await _to_the_boss()
	await _turn(TURN_DEG_S, COMES_WITHIN_S, func(): return _card_open() or _game.run.stage != 2)
	_t.check("who turns on and on rides on without a card at %d Hz" % hz, not _card_open() and _game.run.stage == 3, "open %s, park %d" % [_card_open(), _game.run.stage])
	_t.check("and is still owed the turn at %d Hz" % hz, _game.player.tree.turn_pending() or _card_open())
	if _card_open():
		_take_card()
