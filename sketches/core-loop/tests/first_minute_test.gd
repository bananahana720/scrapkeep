extends SceneTree
# guards: src/presentation/flourish_player.gd reading _left_out _advance
# smoke: fixed-fps=60 (the lines follow the game's clock, and two minutes of it are played)

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

# The first minute of a new player, through the launch take, with a ball that never stops. Moss's
# hello is the first thing said: the crew's ticket is left out, and nothing is held for it. The pilot's own first line follows
# after the first run's own rest, however late that falls, and nothing else is said in between or in the first
# START_S after the arrival. The next run has the ticket.

# The pilot's line may come fifteen seconds after the arrival and keeps fifteen quiet after it (moment_rows.gd, "opening").
const START_S := 30.0
const LOST_AFTER_S := 150.0
const STEP := 1.0 / 30.0
const SLOW := 6.0
const PUSH := 12.0

var _t := T.new("first_minute_test")
var _game
var _clock := 0.0
var _arrived_on := 0
var _said: Array = []
var _picked: Array = []
var _ticket_words: Array = []
var _ticket_nodes := 0
var _cold_open_ran := false
# The frames on which the row held the screen's one card, with a ticket or without.
var _card_held := 0
var _hello_read_at := -1.0


func _initialize() -> void:
	Engine.max_physics_steps_per_frame = 1
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _bubble():
	return _game.get_node("Workshop").bubble


func _start_run() -> void:
	var take = _game.launch_take
	_game.flow.show_title()
	await process_frame
	await process_frame
	_game.presentation.flourish.stop_all()
	_game.hud.launch_card.visible = false
	_game.flow.press_start()
	await process_frame
	await process_frame
	_game.screen_key(KEY_1)
	take.set_process(false)
	while take.phase in [LaunchTake.WIND, LaunchTake.COVER]:
		take.advance(STEP)
		await process_frame
	_game.player.source = Intent.Scripted.new()
	while take.busy():
		take.advance(STEP)
		await process_frame


# One frame of play: the ball is pushed on whenever it slows, round in a wide turn.
func _play_frame() -> void:
	var ball = _game.player
	if ball.state.velocity.length() < SLOW:
		ball.set_velocity_now(Vector3(cos(_clock * 0.5), 0.0, sin(_clock * 0.5)) * PUSH)
	await process_frame
	_clock += _game.get_process_delta_time()
	var flourish = _game.presentation.flourish
	if flourish.playing and flourish.id == "cold_open":
		_cold_open_ran = true
		_card_held += int(_game.ctx.screen_busy.holds(flourish.SLOT))
		for node in flourish.live_nodes():
			if not node.is_visible_in_tree():
				continue
			_ticket_nodes += 1
			for label in node.find_children("*", "Label", true, false):
				if label.is_visible_in_tree() and label.text != "" and not label.text in _ticket_words:
					_ticket_words.append(label.text)
	if _hello_read_at < 0.0 and not _said.is_empty() and not _bubble().greeting():
		_hello_read_at = _clock


func _opening() -> Dictionary:
	for pick in _picked:
		if pick.moment == "opening":
			return pick
	return {}


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.bot_driven = false
	_game.launch_take.force_live = true
	_bubble().said.connect(func(mood: String): _said.append({"at": _clock, "since_arrival": (Engine.get_process_frames() - _arrived_on) / 60.0, "mood": mood, "text": _bubble().text}))
	_game.ctx.lines.director.picked.connect(func(id: String, moment: String): _picked.append({"at": _clock, "id": id, "moment": moment}))

	var events: GameEvents = _game.events
	var _told := events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: _arrived_on = Engine.get_process_frames())
	await _start_run()
	_clock = 0.0
	while _clock < LOST_AFTER_S and (_clock < START_S or _opening().is_empty()):
		await _play_frame()

	var first: Dictionary = _said[0] if not _said.is_empty() else {}
	var early := _said.filter(func(line: Dictionary) -> bool: return line.since_arrival < START_S)
	var opening := _opening()
	_t.check("the first thing said to a new player is Moss's hello", first.get("mood", "") == "exchange" and String(first.get("text", "")).begins_with("Moss: ")
		and first.at < START_S, "first %s" % [first])
	_t.check("the cold open runs without drawing its ticket", _cold_open_ran and _ticket_nodes == 0, "ran %s, frames with a ticket %d, words %s" % [_cold_open_ran, _ticket_nodes, _ticket_words])
	_t.check("and without holding the screen's one card", _cold_open_ran and _card_held == 0, "%d frames" % _card_held)
	_t.check("no third line in the first %d seconds" % START_S, early.size() <= 2, "%s" % [early])
	_t.check("the pilot's first line is said after the hello and is not lost", not opening.is_empty() and _said.size() >= 2
		and absf(float(_said[1].at) - float(opening.at)) < 0.5, "opening %s, said %s" % [opening, _said])
	_t.check("the first run's rest lies between the hello, read, and the pilot's line", not opening.is_empty() and _hello_read_at >= 0.0
		and float(opening.at) - _hello_read_at >= MomentWatch.FIRST_RUN_REST - 0.5, "read at %.1f, opening at %.1f" % [_hello_read_at, float(opening.get("at", -1.0))])

	_cold_open_ran = false
	_card_held = 0
	_ticket_words.clear()
	await _start_run()
	_clock = 0.0
	while _clock < START_S and _ticket_words.is_empty():
		await _play_frame()
	var words: Array = FlourishRows.pieces("cold_open", false)[0].text
	_t.check("the next run has the ticket, with its words", _ticket_words.any(func(line): return line in words), "ran %s, words %s" % [_cold_open_ran, _ticket_words])
	_t.check("and holds the card for it", _card_held > 0)

	_game.bot_driven = true
	var code: int = _t.verdict()
	_game.free()
	quit(code)
