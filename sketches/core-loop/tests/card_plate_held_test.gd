# smoke: fixed-fps=60
extends SceneTree
# guards: src/presentation/flourish_player.gd _sync_layer _slot_free _start

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# A name plate held back because it would cover the ball, or the gates' own words, holds no card slot:
# nobody sees it, so another card may have the screen. When the way is clear it claims again, after
# whatever took the screen meanwhile, and it comes once.

const ROW := "brindle_arrival"
const OTHER := "test:card"


# The gates' own words, over the whole screen.
class Words:
	extends Node

	var up := false

	func keep_clear_rects() -> Array[Rect2]:
		var out: Array[Rect2] = []
		if up:
			out.append(Rect2(-4000.0, -4000.0, 12000.0, 12000.0))
		return out


var _t := T.new("card_plate_held_test")
var _game
var _player
var _busy
var _clock := 0.0
var _lost: Array[String] = []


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


func _plate_seen() -> bool:
	return _player.live_nodes().any(func(node): return node is Control and node.is_visible_in_tree())


func _state() -> String:
	return "playing %s, card %s, plate seen %s, lost %s" % [_player.id, _busy.showing(), _plate_seen(), _lost]


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _settle(0.1)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _settle(0.1)
	ClearScreen.now(_game)
	await _settle(1.0)
	_player = _game.presentation.flourish
	_busy = _game.ctx.screen_busy
	_busy.lost.connect(func(key: String): _lost.append(key))

	var covering := [true]
	_player.in_the_way = func(_plates: Array, _waiting: bool) -> bool: return covering[0]
	await _held_back("the ball", func(on: bool): covering[0] = on)

	var words := Words.new()
	root.add_child(words)
	words.add_to_group(FlourishPlayer.SPEECH_KEEP_CLEAR_GROUP)
	covering[0] = false
	await _held_back("the gates' words", func(on: bool): words.up = on)
	quit(_t.verdict())


func _held_back(what: String, cover: Callable) -> void:
	_player.stop_all()
	# Nothing the crew still owes may take the slot between the checks.
	_game.get_node("Workshop").bubble.stand_down()
	_busy.drop_all()
	_lost.clear()
	cover.call(true)
	_player.play(ROW, 1, {}, "full")
	await _settle(0.3)
	_t.check("planted control: a plate over %s is not seen" % what, _player.id == ROW and not _plate_seen(), _state())
	_t.check("a plate held back for %s leaves the card slot free" % what, _busy.showing() == "", _state())
	var taken: bool = _busy.claim(OTHER, ScreenBusy.Rank.FIND)
	_t.check("another card gets the screen while it is held back for %s" % what, taken, _state())
	cover.call(false)
	_lost.clear()
	await _settle(FlourishPlayer.QUEUE_WAIT + 1.0)
	_t.check("the way clear of %s, the plate does not cut off the card that is up" % what,
		_busy.holds(OTHER) and not _plate_seen() and _lost.is_empty(), _state())
	_t.check("waiting behind that card, the plate is not thrown away (%s)" % what, _player.id == ROW, _state())
	_busy.done(OTHER)
	await _settle(0.1)
	_t.check("then it claims the screen again and is seen (%s)" % what,
		_busy.showing() == FlourishPlayer.SLOT and _plate_seen(), _state())
	_lost.clear()
	var flips := 0
	var seen := _plate_seen()
	for i in 30:
		await process_frame
		if _plate_seen() != seen:
			seen = not seen
			flips += 1
	_t.check("it stays up without flicker (%s)" % what, flips == 0 and _lost.is_empty(), "%d flips, %s" % [flips, _state()])
	_player.stop_all()
	cover.call(true)
	_player.play(ROW, 1, {}, "full")
	await _settle(FlourishPlayer.QUEUE_WAIT + 1.0)
	_t.check("held back for %s with the screen free, it is let go after its wait" % what, not _player.playing, _state())
	cover.call(false)
