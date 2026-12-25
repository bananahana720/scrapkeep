# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const T := preload("res://tests/support/t.gd")

# The first driving lesson is a card like any other: refused the card slot it is not drawn, and
# taken off it goes. It comes back when the slot is free, with its time still to run.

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
	_busy.claim(OTHER, ScreenBusy.Rank.STORY)
	await _settle(2.0)
	_t.check("with another card up, the driving lesson is not drawn", not _taught() and _busy.holds(OTHER), _state())
	await _settle(8.0)
	_t.check("waiting does not use up the lesson", _lessons.drive_leads(), _state())
	_busy.done(OTHER)
	await _settle(0.3)
	_t.check("with the slot free it comes, and holds it", _taught() and _busy.showing() == "hud:teach", _state())
	_t.check("planted control: a card that outranks it takes the slot", _busy.claim(OTHER, ScreenBusy.Rank.VICTORY), _state())
	_t.check("the lesson is gone the moment the slot is", not _taught(), _state())
	await _settle(1.0)
	_t.check("and stays away while that card is up", not _taught(), _state())
	_busy.done(OTHER)
	await _settle(0.3)
	_t.check("then it comes back", _taught() and _busy.showing() == "hud:teach", _state())
	quit(_t.verdict())
