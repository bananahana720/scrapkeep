extends "res://tests/support/choice_play.gd"
# smoke: timeout=600s fixed-fps=60

const RunStore := preload("res://src/core/run_store.gd")

# Nothing a player is owed gets lost, and it never comes two at a time.
# - A save from before there were turns owes two: one opens, after ten seconds of steering, and the next one waits for the
#   next park. In the last park the rest comes too, one by one. At 60, 90 and 120 Hz.
# - Quitting while the card behind the boss is open, "later" there, and a new start of the park before a card has opened: it comes again.
# Plants: --plant-on-landing opens what is owed as soon as the ball is down, --plant-no-ahead never asks before the ride.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _open_game("choices_owed_test")
	var usual := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _old_save(hz)
	Engine.physics_ticks_per_second = usual
	await _quit_behind_the_boss()
	await _later_behind_the_boss()
	await _again_before_the_card()
	_sounds_with_the_card()
	_close_game()
	quit(_t.verdict())


func _old_save(hz: int) -> void:
	await _new_run(SABLE)
	_game.flow.enter_stage(5, CROSSING, false)
	await _tick()
	_game.flow.show_title()
	var store := RunStore.new(_dir + "run.json")
	var doc: Dictionary = store.load()
	doc.erase("craft_turns")
	_t.check("%d Hz: a save without turns is written" % hz, store.save(doc) == "" and not RunStore.new(_dir + "run.json").load().has("craft_turns"))
	_opened = []
	_t.check("%d Hz: it goes on" % hz, _game.flow.resume_run() and _game.run.stage == 5)
	_game.player.tree.open_checkpoint()
	await _arrive()
	await _play(COMES_WITHIN_S, _card_open)
	_take_card()
	await _play(ChoiceWait.STEERED_S * 2.0)
	_t.eq("%d Hz: the first of two owed turns opens, and nothing else in that park" % hz, _opened.map(func(row): return [row["stage"], row["depth"]]), [[5, -1]])
	await _cross()
	await _arrive()
	var tree = _game.player.tree
	while tree.pending() and _opened.size() < 6:
		await _play(COMES_WITHIN_S, _card_open)
		if not _card_open():
			print("still owed: blocked %s, busy %s, card %s, opens %s, steered %.1f, state %s, stage %d, offer %s" % [_game.flow.choice_blocked(), _game.ctx.screen_busy.busy(), _game.ctx.screen_busy.showing(),
				_game.world.park_opens(), _game.flow.choice_wait.steered_s(), _game.flow.state_name(), _game.run.stage, tree.offered(tree.class_id, tree.next_depth())])
			break
		_take_card()
	_t.eq("%d Hz: the second opens in the next" % hz, _opened.slice(1, 2).map(func(row): return [row["stage"], row["depth"]]), [[6, -2]])
	_t.check("%d Hz: ten seconds of steering before each" % hz, _opened.all(func(row): return row["steered"] >= ChoiceWait.STEERED_S - 0.05),
		str(_opened.map(func(row): return snappedf(row["steered"], 0.01))))
	_t.check("%d Hz: in the last park all that is owed comes" % hz, not tree.pending() and tree.turns.size() == 2, "%s, %d of %d" % [tree.turns, tree.picks.size(), tree.allowed])


func _behind_the_boss() -> void:
	await _new_run(SABLE)
	_game.flow.enter_stage(2, CROSSING, false)
	await _arrive()
	await _play(1.0)
	_fell_boss()
	await _play(COMES_WITHIN_S, func(): return _card_open() or _game.run.stage != 2)


func _comes_on_arrival(what: String, depth: int) -> void:
	_opened = []
	await _arrive()
	await _play(COMES_WITHIN_S, _card_open)
	_t.check(what, _card_open() and _shop.pick.depth == depth and _steered >= ChoiceWait.STEERED_S - 0.05, "open %s, %.2f s of steering, %s" % [_card_open(), _steered, _opened])


func _quit_behind_the_boss() -> void:
	await _behind_the_boss()
	_t.check("the card is open behind the boss", _card_open() and _game.flow.state_name() == "victory")
	_game.flow.show_title()
	_t.check("quitting closes it", not _card_open() and not paused)
	_t.check("the run goes on in the next world", _game.flow.resume_run() and _game.run.stage == 3)
	await _comes_on_arrival("and the turn is offered there, after the wait", -1)
	_take_card()


func _later_behind_the_boss() -> void:
	await _behind_the_boss()
	_shop.pick.later.emit()
	await _play(COMES_WITHIN_S, func(): return _game.run.stage == 3)
	_t.check("put off, the ride begins all the same", _game.run.stage == 3 and not _card_open())
	await _comes_on_arrival("and the turn comes back after the wait", -1)
	_take_card()


func _again_before_the_card() -> void:
	await _new_run(SABLE)
	await _cross()
	await _arrive()
	await _play(3.0)
	_t.check("an upgrade is owed and has not opened", _game.player.tree.pending() and not _card_open())
	_game.flow.retry_stage()
	await _comes_on_arrival("after a new start of the park it still comes", _game.player.tree.next_depth())
	_take_card()
