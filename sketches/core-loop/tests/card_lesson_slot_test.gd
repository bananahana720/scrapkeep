# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/first_steps.gd hold_back step
# guards: src/ui/hud.gd _step_cards

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const FirstSteps := preload("res://src/ui/first_steps.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

# The first driving lesson comes to a ball that has lain still for DRIVE_WAIT, so the ball is held here.
#   - If another card is up just then, the keys stand by the ball and that card keeps the slot.
#   - Otherwise the lesson is a card like any other: it holds the slot, and taken off it goes. It comes back when the slot
#     is free, with its time still to run.

const OTHER := "test:card"

var _t := T.new("card_lesson_slot_test")
var _game
var _busy
var _lessons
var _clock := 0.0


func _initialize() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await process_frame
		_clock += _game.get_process_delta_time()


func _taught() -> bool:
	return "roll" in _lessons.shown_ids()


func _state() -> String:
	return "lesson %s, leads %s, card %s" % [_taught(), _lessons.drive_leads(), _busy.showing()]


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _settle(0.1)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_busy = _game.ctx.screen_busy
	_lessons = _game.hud.first_steps
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The crew's hello, asked for at the end of this frame, is not what this is about.
	await process_frame
	_game.get_node("Workshop").bubble.stand_down()
	_game.presentation.flourish.stop_all()
	_game.hud.launch_card.hide()
	# Nor are a pilot's first words, which come in the first calm there is.
	ClearScreen.openings_heard(_game)
	ClearScreen.hold_ball(_game)
	_busy.claim(OTHER, ScreenBusy.Rank.STORY)
	await _settle(FirstSteps.DRIVE_WAIT - 1.0)
	_t.check("before the ball has lain still long enough, the driving lesson is not drawn", not _taught() and _busy.holds(OTHER), _state())
	await _settle(2.0)
	_t.check("due behind another card, the keys stand by the ball and that card keeps the slot", _taught() and _busy.holds(OTHER) and not _lessons.drive_leads(), _state())
	_busy.done(OTHER)
	await _settle(0.3)
	_t.check("they stay when that card goes, and take the slot from nobody", _taught() and _busy.showing() != "hud:teach", _state())
	_lessons.new_run()
	await _settle(FirstSteps.DRIVE_WAIT + 0.3)
	_t.check("with the slot free it comes, and holds it", _taught() and _busy.showing() == "hud:teach", _state())
	_t.check("planted control: a card that outranks it takes the slot", _busy.claim(OTHER, ScreenBusy.Rank.VICTORY), _state())
	_t.check("the lesson is gone the moment the slot is", not _taught(), _state())
	await _settle(8.0)
	_t.check("and stays away while that card is up", not _taught() and _busy.holds(OTHER), _state())
	_t.check("waiting does not use up the lesson", _lessons.drive_leads(), _state())
	_busy.done(OTHER)
	await _settle(0.3)
	_t.check("then it comes back", _taught() and _busy.showing() == "hud:teach", _state())
	quit(_t.verdict())
