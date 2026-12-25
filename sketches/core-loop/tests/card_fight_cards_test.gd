# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FlourishPlayer := preload("res://src/presentation/flourish_player.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# Big cards wait out a miniboss or rogue fight. A boss's arrival card belongs to the fight and shows
# in it. A card that gives something waits however long the fight is; a plain stamp is let go after
# its wait.

const GIVES := "patch_sign_on"
const PLAIN := "spillway_clear"
const OWN := "brindle_arrival"

var _t := T.new("card_fight_cards_test")
var _game
var _player
var _bubble
var _busy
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


# Seconds until `seen` is true, or -1.
func _within(seconds: float, seen: Callable) -> float:
	var from := _clock
	while _clock < from + seconds:
		if seen.call():
			return _clock - from
		await process_frame
		_clock += _game.get_process_delta_time()
	return -1.0


func _words_seen() -> bool:
	return _player.live_nodes().any(func(node): return node is Control and node.is_visible_in_tree())


func _fight(on: bool) -> void:
	if on:
		_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	else:
		_busy.fight_over()


func _clear() -> void:
	_fight(false)
	_player.stop_all()
	_bubble.stand_down()
	ClearScreen.cards(_game)
	_game.hud.part_name.clear()
	await _settle(1.0)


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
	_bubble = _game.get_node("Workshop").bubble
	_busy = _game.ctx.screen_busy

	await _big_cards()
	quit(_t.verdict())


func _big_cards() -> void:
	await _clear()
	_fight(true)
	_player.play(GIVES, 1, {}, "full")
	await _settle(FlourishPlayer.QUEUE_WAIT + 1.0)
	_t.check("a card that gives something waits through the fight",
		not _words_seen() and _player.id == GIVES, "playing %s, seen %s" % [_player.id, _words_seen()])
	_fight(false)
	var seen := await _within(4.0, _words_seen)
	_t.check("and is seen after it", seen >= 0.0 and _player.id == GIVES, "playing %s, after %.2f s" % [_player.id, seen])

	await _clear()
	_fight(true)
	_player.play(GIVES, 1, {}, "full")
	await _settle(0.3)
	_player.play(OWN, 1, {}, "full")
	await _settle(0.3)
	_t.check("the fight's own card is not held up behind it", _player.id == OWN and _words_seen(), "playing %s" % _player.id)
	_t.check("and the card it took the player from is still to come", GIVES in _player.queued(), "queued %s" % [_player.queued()])

	await _clear()
	_fight(true)
	_player.play(PLAIN, 1, {}, "full")
	await _settle(0.3)
	_t.check("a plain stamp waits in a fight", not _words_seen(), "playing %s, seen %s" % [_player.id, _words_seen()])
	await _settle(FlourishPlayer.QUEUE_WAIT + 1.0)
	_t.check("and is let go after its wait", not _player.playing, "playing %s" % _player.id)

	await _clear()
	_fight(true)
	_player.play(OWN, 1, {}, "full")
	await _settle(0.3)
	_t.check("planted control: a boss's arrival card shows in the fight", _words_seen(),
		"playing %s, card %s" % [_player.id, _busy.showing()])
