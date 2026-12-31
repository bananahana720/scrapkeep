# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/screen_busy.gd step leaving
# guards: src/ui/moss_bubble.gd hush _mark_leaving
# guards: src/presentation/flourish_player.gd _old_card_leaving

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# A new card waits until the one before it is gone from the picture, not only until it gave the card
# slot back: a speech card that is still fading has no Warden's card drawn over it.

const CARD := "gate_warden_reveal"
const CALM_WITHIN_S := 20.0

var _t := T.new("card_fade_over_test")
var _game
var _player
var _bubble
var _clock := 0.0


func _initialize() -> void:
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _settle(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		await process_frame
		_clock += _game.get_process_delta_time()


func _card_seen() -> bool:
	return _player.live_nodes().any(func(node): return node is Control and node.is_visible_in_tree())


func _speech_seen() -> bool:
	return _bubble.is_visible_in_tree() and _bubble.modulate.a > 0.01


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
	# A park's own machines are there from the first second, and a fight takes any speech card down.
	var waited := 0.0
	while _bubble.in_combat() and waited < CALM_WITHIN_S:
		await _settle(0.25)
		waited += 0.25
	_t.check("the start of the ride is calm again", not _bubble.in_combat(), "after %.2f s" % waited)
	await _card_over("the card takes the slot from the speech", false)
	await _card_over("the speech was already fading", true)
	await _card_after_a_lost_fade()
	quit(_t.verdict())


func _card_over(what: String, hushed_first: bool) -> void:
	_player.stop_all()
	_bubble.stand_down()
	ClearScreen.cards(_game)
	await _settle(1.0)
	_bubble.say_line("sable", "Counting the gates again.")
	await _settle(0.5)
	_t.check("planted control: the speech card is up (%s)" % what, _speech_seen(), "alpha %.2f" % _bubble.modulate.a)
	# In slow motion the fade takes long enough to be seen.
	Engine.time_scale = 0.25
	if hushed_first:
		_bubble.hush()
		await process_frame
	_player.play(CARD, 1, {}, "full")
	var both := 0
	var frames := 0
	while frames < 240 and (_speech_seen() or not _card_seen()):
		if _speech_seen() and _card_seen():
			both += 1
		await process_frame
		frames += 1
	if _speech_seen() and _card_seen():
		both += 1
	Engine.time_scale = 1.0
	_t.check("no frame draws the two together (%s)" % what, both == 0, "%d frames" % both)
	_t.check("and the card comes once the speech is gone (%s)" % what, _card_seen() and not _speech_seen(),
		"card %s, speech alpha %.2f, after %d frames" % [_card_seen(), _bubble.modulate.a if _bubble.visible else 0.0, frames])


# A fade that is cut off is never taken back: the next card still comes.
func _card_after_a_lost_fade() -> void:
	_player.stop_all()
	_bubble.stand_down()
	ClearScreen.cards(_game)
	await _settle(1.0)
	_game.ctx.get("screen_busy").leaving("moss", true)
	_player.play(CARD, 1, {}, "full")
	await _settle(0.1)
	_t.check("planted control: the card waits for the one leaving", not _card_seen())
	await _settle(1.5)
	_t.check("a fade never taken back does not keep the card away", _card_seen())
