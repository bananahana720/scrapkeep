# smoke: fixed-fps=60
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# Crew talk and a part's name wait out a miniboss or rogue fight, and come once it is over.

const PART := "loose_trigger"
# A stage of a world the crew has not spoken in yet.
const BOSS_WORLD_STAGE := 5

var _t := T.new("card_fight_wait_test")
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


func _named() -> bool:
	return not _game.hud.part_name.drawn_words().is_empty()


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


# The crew greets a stage they have not spoken in yet.
func _enter(stage: int) -> void:
	_game.run.stage = stage
	_game.events.stage_entered.emit(stage, false)
	ClearScreen.arrived(_game)
	_player.stop_all()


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

	await _talk()
	await _boss_line()
	await _part_names()
	quit(_t.verdict())


func _talk() -> void:
	await _clear()
	_enter(2)
	var said := await _within(6.0, func(): return _bubble.greeting())
	_t.check("planted control: out of a fight the crew greets a new stage", said >= 0.0, "after %.2f s" % said)
	await _clear()
	_enter(3)
	# The stage's own event ends the fights before it, so this one begins after it.
	_fight(true)
	said = await _within(3.0, func(): return _bubble.greeting())
	_t.check("in a miniboss fight the crew's hello waits", said < 0.0, "said after %.2f s: %s" % [said, _bubble.text])
	_fight(false)
	said = await _within(8.0, func(): return _bubble.greeting())
	_t.check("the hello comes once the fight is over", said >= 0.0, "after %.2f s" % said)


# The boss's arena opens while the crew's hello still waits out a fight.
func _boss_line() -> void:
	await _clear()
	# The last stage of a world is the one that ends at its boss.
	_enter(_game.ctx.stages.last_of(_game.ctx.stages.world_of(BOSS_WORLD_STAGE)))
	# A line waits for a thrown ball to land, and in a park the ball rolls on into a launcher.
	ClearScreen.hold_ball(_game)
	_fight(true)
	await _settle(0.5)
	_t.check("planted control: the hello is waiting", not _bubble.visible, _bubble.text)
	_game.events.boss_arena_entered.emit()
	var said := await _within(6.0, func(): return _bubble.visible and _bubble.text != "" and not _bubble.greeting())
	_t.check("the boss's own line does not wait behind the hello", said >= 0.0, "after %.2f s: %s" % [said, _bubble.text])


func _part_names() -> void:
	await _clear()
	_game.run.parts.clear()
	_fight(true)
	_game.run.add_part(PART, "drop")
	var early := await _within(2.0, _named)
	_t.check("in a fight an ordinary part's name waits", early < 0.0, "named after %.2f s" % early)
	_fight(false)
	# A find that has a card of its own is named by it, any other at the ball.
	var carded: bool = _game.presentation.has_find_card(PART)
	var named := await _within(8.0, func(): return _named() or not _game.presentation.ceremony.view.card.is_empty() \
		or _game.presentation.banner.showing())
	_t.check("it is named once the fight is over", named >= 0.0, "after %.2f s, it had a card of its own: %s, card up %s" % [named, carded, _busy.showing()])
