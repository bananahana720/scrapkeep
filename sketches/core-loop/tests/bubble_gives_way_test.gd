extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const Hud := preload("res://src/ui/hud.gd")
const ObjectiveView := preload("res://src/ui/objective_view.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Intent := preload("res://src/movement/intent.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# One thing to read at a time (moss_bubble.gd _tick_turn): the stage's hello and the Warden's
# line give the screen to a comic beat's words and take their turn again when the beat has been
# read. The line on a Warden or a boss comes when their name card has gone, never beside it.
#
#   W0     the cards hear a sighting before the bubble does, so the reveal card is already
#          reading when the bubble asks
#   W1-W3  by the game's real sighting: the flume Warden's reveal card comes up over the crew's
#          hello; the hello goes down and takes its turn when the card has gone, and the
#          Warden's line follows it
#   W4-W5  a written Warden's line that is up when a beat starts goes down and comes back whole
#   W6-W7  it waits behind any card that takes the screen, and a shot ends it there
#   H1-H2  a hello never starts under a beat
#   H3-H6  a hello that is up when a beat starts goes down, keeps its line, leaves the talk key
#          to the world, and comes back at the same line
#   H7     cruise speed leaves a held hello behind, as it leaves one that is up
#   H8     the Warden's engagement ends a held hello
#   H9     a shot ends a held hello whose first line was read; one set aside unread comes back for its whole time,
#          whatever the ball did meanwhile, and ends there
#   H10-11 a hello waits behind any card that takes the screen, and comes back when it has gone
#   H12    a warning goes up over a held hello, and the hello is over
#   H13-18 a ball that rolls slowly leaves the crew's talk behind too, in any park, some seconds after it could be
#          read; one that stands still or trembles keeps it, and only a real stop starts the count again
#   H19-22 a shot or a hook lets the first line stand until it could be read and ends the talk there; later it ends it
#          at once, and the next hello starts afresh
#   H23-24 a hello goes down while a warning on the ground lives, and comes back a breath after it
#   H25-26 what is no danger leaves a hello up, and no quiet line starts over it
#   H27    a hit at low hull ends a hello, read or not, and the word about the hull is up soon after
#   H27b   one that is only due then does not get in before that word, and comes after it
#   H28    a hello does not begin under a warning on the ground or within a breath of one
#   H29-30 a hello held too long is not taken up again
#   P1-P4  while a crew shows the ball its plates no line begins, a danger call excepted; the one
#          that was due begins when the plates are past, and one already up is not taken down
#   G1-G3  no quiet line begins in the gap between two attacks: it waits for a breath after a fight
#          and after a warning on the ground, a danger call excepted
#   G4-G5  a greeting that warnings take down starts over once, and not again
#   G6-G7  a park greets with its first words until it was reached in an earlier run, and then with others
#   G8     each line of a greeting may come back once, not the greeting as a whole
#   F1-F2  a find that waits for the screen has it before any line, a danger call and a pilot's first
#          words excepted
#   B1     a boss's name card introduces them: no written line beside it, and the line after it
#   B2     an intro waits behind a hello that is waiting its own turn
#   O1-O5  in a named fight the line that says what to do and the talk never stand together: the one that is up is read
#          first, a danger call and a finished job excepted
#   R1-R2  what is told while water carries the ball is up though cards are held back, and goes with the ride

# PLANT --plant-no-line -> [W3b the Warden's line follows the hello]
# PLANT --plant-no-shot -> [W7 a shot under the title ends it]
# PLANT --plant-passes-finds -> [F1 a line waits behind a find that waits, also with a pilot's first words owed]
# PLANT --plant-order-deaf -> [O1 nobody jokes over the line that says what to do, a danger call excepted]
# PLANT --plant-hello-dropped -> [H11 and comes back when the title has gone]

const SETTLE_FRAMES := 12
const DT := 0.1
const LONG_S := 60.0
const LANDING_S := 10.0
const BREATH_S := 3.0
const HULL_SOON_S := 1.5
const HULL_LATE_S := 8.0
const HELLO_LATE_S := 20.0
const BEAT := "spillway_clear"

class Plates extends Node:
	var up := false
	func showing() -> bool:
		return up

var _game
var _bubble: MossBubble
var _beat
var _phase := "boot"
var _frames := 0
var _first_line := ""
var _gone_at_once := false
var _was_due := false
var _told_first := ""
var _told_after_s := 0.0
var _t := T.new("bubble_gives_way_test")


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _intro(zone: String, subject: String, pilot := "") -> Dictionary:
	for row in LoreRows.ROWS:
		if row["kind"] == "intro" and row["zone"] == zone and row["subject"] == subject and row.get("pilot", "") == pilot:
			return row
	return {}


func _showing(row: Dictionary) -> bool:
	return not row.is_empty() and _bubble.visible and _bubble.text == row["text"]


func _press(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event, true)


func _enter_flume() -> void:
	_game.flow.enter_stage(2, Vector3.ZERO, false)


func _hello() -> void:
	_bubble._zones_played.clear()
	_bubble._begin_exchange(_game.run.stage)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_frames += 1
	if _phase != "boot" and _frames < SETTLE_FRAMES:
		return false
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_bubble = _game.get_node("Workshop").bubble
			_beat = _game.presentation.flourish
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_phase = "flume"
			_frames = 0
		"flume":
			# A calm test game places no Warden; the reveal reads the real one's kind.
			ClearScreen.now(_game)
			_game.flow.force_warden = true
			_enter_flume()
			_phase = "checks"
			_frames = 0
		"checks":
			# The stage's own name card has the screen first; the hello waits for it.
			ClearScreen.now(_game)
			_wardens_line()
			_hellos()
			_plates()
			_gap_between_attacks()
			_greeting_under_warnings()
			_greets_anew()
			_waiting_find()
			_boss_line()
			_orders()
			_on_the_way()
			_enter_flume()
			_phase = "landing"
			_frames = 0
		"landing":
			# The ball lands, and nobody has a word in a park's first seconds: those pass first.
			_rest_of_all(5.0)
			if _seconds() >= LANDING_S:
				_calm_over_hello()
				_phase = "breath"
				_frames = 0
		"breath":
			# A blow keeps the hello back until the running game has counted a breath.
			_rest_of_all(5.0)
			if _seconds() >= BREATH_S:
				ClearScreen.now(_game)
				_hello()
				_phase = "hull_hello"
				_frames = 0
		"hull_hello":
			_rest_of_all(5.0)
			_first_line = _bubble.text if _bubble.visible and _talk_is_on() else ""
			if _first_line == "" and _seconds() < HULL_LATE_S:
				return false
			_hull(0.2)
			_phase = "hull_said"
			_frames = 0
		"hull_said":
			_rest_of_all(0.0)
			if not _word_is_up() and _seconds() < HULL_LATE_S:
				return false
			_the_hull_was_told()
			_forget_the_hull()
			_phase = "due_breath"
			_frames = 0
		"due_breath":
			_rest_of_all(5.0)
			if _seconds() >= BREATH_S:
				_hull_under_a_due_hello()
				_phase = "due_said"
				_frames = 0
		"due_said":
			_rest_of_all(0.0)
			if not _bubble.visible and _seconds() < HULL_LATE_S:
				return false
			_told_first = _picked() if _bubble.visible and not _talk_is_on() else ""
			_told_after_s = _seconds()
			_phase = "due_hello"
			_frames = 0
		"due_hello":
			_rest_of_all(5.0)
			if not (_bubble.visible and _talk_is_on()) and _seconds() < HELLO_LATE_S:
				return false
			_see("H27b a hello that is due when the hull is hit does not get in before the word about it, and comes after it", _was_due
				and _told_first == "low_health" and _told_after_s <= HULL_SOON_S and _bubble.visible and _bubble.text == _first_line,
				"due %s, first '%s' after %.2f s, then '%s' after %.1f s" % [_was_due, _told_first, _told_after_s, _bubble.text, _seconds()])
			print("bubble_gives_way_test: %s" % ("PASS" if _t.verdict() == 0 else "FAIL"))
			quit(_t.verdict())
			return true
	return false


func _wardens_line() -> void:
	var line := _intro("1-2", "warden")
	# The run's cold open is still reading after the jump to the flume, and the hello waits for it.
	_beat.stop_all()
	_hello()
	_bubble._process(DT)
	var hello: String = _bubble.text
	_t.check("the flume crew's hello is up", _bubble.visible and _bubble._exchange.size() > 1 and _bubble._exchange_index == 0, "bubble '%s'" % hello)
	var heard: Array = _game.events.warden_sighted.get_connections().map(func(c): return c["callable"].get_object())
	var cards: int = heard.find(_game.presentation.flourish_cues)
	_t.check("W0 the cards hear a sighting before the bubble", cards >= 0 and cards < heard.find(_bubble),
		"cards %d, bubble %d of %d listeners" % [cards, heard.find(_bubble), heard.size()])
	_game.flow._read_sighting(_game.flow._warden_at)
	_t.check("W1 the flume Warden's sighting plays its reveal card", _beat.id == "flume_warden_reveal" and _game.presentation.reading(),
		"beat '%s', reading %s" % [_beat.id, _game.presentation.reading()])
	_bubble._process(DT)
	_t.check("W2 the hello goes down for the card", not _bubble.visible and not _bubble._exchange.is_empty(),
		"bubble '%s', hello lines %d" % [_bubble.text, _bubble._exchange.size()])
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("W3 the card gone, the hello is back at its line", _bubble.visible and _bubble.text == hello, "bubble '%s'" % _bubble.text)
	if T.plant_active("--plant-no-line"):
		_bubble.stand_down()
	for i in _bubble._exchange.size():
		_press("cl_interact")
	_t.check("W3b the Warden's line follows the hello", _showing(line), "bubble '%s'" % _bubble.text)
	_t.check("the beat stands in for any card", _beat.play(BEAT) and _game.presentation.reading())
	_bubble._process(DT)
	_t.check("W4 a Warden's line that is up when a beat starts goes down and waits", not _bubble.visible and _bubble._intro_queue.size() == 1,
		"bubble '%s', queued %d" % [_bubble.text, _bubble._intro_queue.size()])
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("W5 and comes back with its whole time", _showing(line) and _bubble._hold >= _bubble.INTRO_HOLD - DT,
		"bubble '%s', hold %.2f s" % [_bubble.text, _bubble._hold])
	var busy = _game.ctx.screen_busy
	var taken: bool = busy.claim("title", busy.Rank.STAGE)
	_bubble._process(DT)
	var down: bool = taken and not _bubble.visible
	busy.done("title")
	_bubble._process(DT)
	_t.check("W6 a Warden's line that loses the screen to a title comes back when it has gone", down and _showing(line),
		"taken %s, down %s, bubble '%s'" % [taken, down, _bubble.text])
	taken = busy.claim("title", busy.Rank.STAGE)
	_bubble._process(DT)
	if not T.plant_active("--plant-no-shot"):
		_game.events.shot_fired.emit("test", Vector3.ZERO, Vector3.ZERO)
	busy.done("title")
	_bubble._process(DT)
	_t.check("W7 a shot under the title ends it", taken and not _bubble.visible, "taken %s, bubble '%s'" % [taken, _bubble.text])
	_bubble._end_intro()


func _write_wardens_line() -> void:
	_bubble._intros_played.clear()
	_bubble._queue_intro("1-2", true)


func _hellos() -> void:
	_beat.play(BEAT)
	_hello()
	_bubble._process(DT)
	_t.check("H1 a hello does not start under a beat", not _bubble.visible and _hello_is_due(),
		"bubble '%s', hello due %d" % [_bubble.text, _bubble._hello_due])
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("H2 and starts when the beat has been read", _bubble.visible and _bubble._exchange.size() > 1 and _bubble._hello_due == 0,
		"bubble '%s', %d lines" % [_bubble.text, _bubble._exchange.size()])
	_press("cl_interact")
	var line: String = _bubble.text
	var index: int = _bubble._exchange_index
	_t.check("the hello is on its second line", index == 1 and _bubble.visible, "line %d, '%s'" % [index, line])
	_beat.play(BEAT)
	_bubble._process(DT)
	_t.check("H3 a hello that is up when a beat starts goes down and keeps its place", not _bubble.visible and _bubble._exchange_index == index
			and not _bubble._exchange.is_empty(), "bubble '%s', line %d" % [_bubble.text, _bubble._exchange_index])
	_press("cl_interact")
	_t.check("H4 the talk key advances nothing it cannot show", _bubble._exchange_index == index and not _bubble.visible,
		"line %d" % _bubble._exchange_index)
	_bubble._process(DT)
	_t.check("H5 it stays down while the beat reads", not _bubble.visible and _game.presentation.reading())
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("H6 and comes back at the same line", _bubble.visible and _bubble.text == line and _bubble._exchange_index == index,
		"bubble '%s', line %d" % [_bubble.text, _bubble._exchange_index])
	_beat.play(BEAT)
	_bubble._process(DT)
	var was: Vector3 = _game.player.state.velocity
	_game.player.state.velocity = Vector3(_game.ctx.tuning.f("cruise") + 2.0, 0.0, 0.0)
	_bubble._process(DT)
	_t.check("H7 cruise speed leaves a held hello behind", _bubble._exchange.is_empty() and not _bubble.visible, "bubble '%s'" % _bubble.text)
	_game.player.state.velocity = was
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("and it does not come back", not _bubble.visible, "bubble '%s'" % _bubble.text)
	_hello()
	_beat.play(BEAT)
	_bubble._process(DT)
	var held: bool = not _bubble.visible and _talk_is_on()
	_game.events.warden_engaged.emit(_game.run.stage)
	_beat.stop_all()
	_bubble._process(DT)
	_t.check("H8 the Warden's engagement ends a held hello", held and _bubble._exchange.is_empty() and not _bubble.visible,
		"held %s, bubble '%s'" % [held, _bubble.text])
	_shots()
	_hello()
	_bubble._process(DT)
	line = _bubble.text
	var busy = _game.ctx.screen_busy
	var taken: bool = _bubble.visible and busy.claim("title", busy.Rank.STAGE)
	if T.plant_active("--plant-hello-dropped"):
		_bubble.dismiss_exchange()
	_bubble._process(DT)
	_t.check("H10 a hello goes down for a title that takes the screen", taken and not _bubble.visible,
		"taken %s, bubble '%s'" % [taken, _bubble.text])
	busy.done("title")
	_bubble._process(DT)
	_t.check("H11 and comes back when the title has gone", line != "" and _bubble.visible and _bubble.text == line, "bubble '%s'" % _bubble.text)
	busy.claim("title", busy.Rank.STAGE)
	_bubble._process(DT)
	busy.done("title")
	_bubble.say_line("moss", "Hull is low.", true)
	var warned: bool = _bubble.visible and _bubble.text != line
	# A hello that still waited its turn would take the screen back on the next step.
	_bubble._process(DT)
	var kept: bool = _bubble.visible and _bubble.text.ends_with("Hull is low.")
	_t.check("H12 a warning goes up over a held hello, and the hello is over", warned and kept,
		"warned %s, bubble '%s'" % [warned, _bubble.text if _bubble.visible else ""])
	_bubble.hush()
	_bubble.hide()
	var cruise: float = _game.ctx.tuning.f("cruise")
	var stood := _talk_stands(func(_s): return 0.0)
	_t.check("H13 a ball that stands still keeps the hello", stood >= LONG_S, "gone after %.1f s" % stood)
	_hello()
	_bubble._process(DT)
	line = _bubble.text
	was = _game.player.state.velocity
	_game.player.state.velocity = Vector3.ZERO
	for i in int(LONG_S / DT):
		_bubble._process(DT)
	_press("cl_interact")
	_t.check("and reads on with the key", _bubble.visible and line != "" and _bubble.text != line, "bubble '%s', the game's own ball at %.1f m/s" % [_bubble.text, was.length()])
	_game.player.state.velocity = was
	# A fast ball drops it as soon as it could be read.
	var read := _talk_stands(func(_s): return cruise * 2.0)
	var rolled := _talk_stands(func(_s): return cruise * 0.5)
	_t.check("H14 one that rolls on slowly leaves it behind, but not before it could be read", read > 1.0 and rolled > read and rolled <= read + 6.0,
		"gone after %.1f s, a fast ball's after %.1f" % [rolled, read])
	var bumped := _talk_stands(func(s): return 0.0 if s > read + 2.0 and s < read + 2.6 else cruise * 0.5)
	_t.check("H15 a bump on the way does not start the count again", bumped > rolled and bumped <= rolled + 1.0, "gone after %.1f s, without a bump after %.1f" % [bumped, rolled])
	var paused_long := _talk_stands(func(s): return 0.0 if s > read + 4.0 and s < read + 10.0 else cruise * 0.5)
	_t.check("H16 a real stop does", paused_long >= read + 14.0 and paused_long <= read + 16.0, "gone after %.1f s, read after %.1f" % [paused_long, read])
	var trembled := _talk_stands(func(s): return 2.5 if int(s * 10.0) % 2 == 0 else 0.5)
	_t.check("H17 a ball that only trembles keeps it", trembled >= LONG_S, "gone after %.1f s" % trembled)
	var here: int = _game.run.stage
	for stage in [2, 3]:
		_game.run.stage = stage
		var fast := _talk_stands(func(_s): return cruise * 2.0)
		var slow := _talk_stands(func(_s): return cruise * 0.5)
		_t.check("H18 the crew's talk in park %d goes by the same rule" % stage, fast > 1.0 and slow > fast and slow <= fast + 6.0,
			"gone after %.1f s, a fast ball's after %.1f" % [slow, fast])
	_game.run.stage = here


# A shot or a hook ends the crew's talk, but never before its first line could be read.
func _shots() -> void:
	var fast := 60.0
	var read := _talk_stands(func(_s: float) -> float: return fast)
	_hello()
	_bubble._process(DT)
	var line: String = _bubble.text
	_step(read + DT)
	var stayed: bool = _bubble.visible and _bubble.text == line
	_beat_reads(true)
	_bubble._process(DT)
	var held: bool = not _bubble.visible and _talk_is_on()
	_press("cl_fire")
	_beat_reads(false)
	_bubble._process(DT)
	_see("H9 a shot ends a held hello whose first line was read", stayed and held and not _talk_is_on() and not _bubble.visible,
		"stayed %s, held %s, bubble '%s'" % [stayed, held, _bubble.text])
	_hello()
	_beat_reads(true)
	_bubble._process(DT)
	held = not _bubble.visible and _talk_is_on()
	var was: Vector3 = _game.player.state.velocity
	_game.player.state.velocity = Vector3(fast, 0.0, 0.0)
	_press("cl_fire")
	_step(1.0)
	_beat_reads(false)
	_bubble._process(DT)
	_see("H9b one set aside unread comes back after a shot and a fast roll", held and _bubble.visible and line != "" and _bubble.text == line,
		"held %s, bubble '%s'" % [held, _bubble.text])
	_game.player.state.velocity = Vector3.ZERO
	_step(read - 3.0 * DT)
	stayed = _bubble.visible and _bubble.text == line
	_step(6.0 * DT)
	_see("H9c for its whole time, and no second line follows", stayed and not _talk_is_on() and not _bubble.visible,
		"stayed %s, bubble '%s'" % [stayed, _bubble.text])
	_game.player.state.velocity = was
	var events: GameEvents = _game.events
	var leaves := {
		"fire": func() -> void: _press("cl_fire"),
		"harpoon": func() -> void: _press("cl_harpoon"),
		"a shot": func() -> void: events.shot_fired.emit("test", Vector3.ZERO, Vector3.ZERO),
		"a hook": func() -> void: events.grapple_fired.emit(Vector3.ZERO),
	}
	for how: String in leaves:
		var early := _talk_stands(_at(0.5, leaves[how]))
		_see("H19 %s before the first line is read: it stays its time, and no second follows" % how, absf(early - read) < 1.5 * DT,
			"gone after %.1f s, read after %.1f" % [early, read])
		var late := _talk_stands(_at(read + 1.0, leaves[how]))
		_see("H20 %s after it is read ends the talk at once" % how, late > read + 0.5 and late <= read + 1.0 + 2.5 * DT,
			"gone after %.1f s, read after %.1f" % [late, read])
	var key := _talk_stands(_at(0.5, func() -> void:
		_press("cl_fire")
		_press("cl_interact")))
	_see("H21 the talk key after a shot ends it, with no second line", key < 1.0, "gone after %.1f s" % key)
	_hello()
	_bubble._process(DT)
	_press("cl_interact")
	_see("H22 the next hello has its second line again", _bubble.visible and _bubble.text != line, "bubble '%s'" % _bubble.text)
	_bubble.stand_down()
	_warned_hello(line)


# A warning on the ground takes the screen from the crew's talk while it lives and for a breath after.
func _warned_hello(line: String) -> void:
	_breathe()
	_hello()
	_bubble._process(DT)
	var up: bool = _bubble.visible and _bubble.text == line
	var mark := Node.new()
	mark.add_to_group(Threat.GROUP)
	root.add_child(mark)
	_bubble._process(DT)
	var down: bool = not _bubble.visible and _talk_is_on()
	_step(3.0)
	_see("H23 a hello goes down for a warning on the ground, and stays down while it lives", up and down and not _bubble.visible,
		"up %s, down %s, bubble '%s'" % [up, down, _bubble.text])
	mark.free()
	_step(1.0)
	var breathes: bool = not _bubble.visible
	_step(0.5)
	_see("H24 and comes back a breath after it", breathes and _bubble.visible and _bubble.text == line,
		"down a second after %s, bubble '%s'" % [breathes, _bubble.text])
	_bubble.stand_down()
	_hello_under_warning(line)
	_old_hello(line)


# What is no danger leaves the crew's talk up, and no quiet line starts over it.
func _calm_over_hello() -> void:
	ClearScreen.now(_game)
	_bubble.hide()
	_breathe()
	var free: bool = _bubble.open_for_line(false) and _bubble.open_for_line(false, true) and _bubble.open_for_line(false, true, true) \
		and _bubble.open_for_first_words() and _may_call(false)
	_hello()
	var line: String = _bubble.text
	_step(0.5)
	var events: GameEvents = _game.events
	var run: RunState = _game.run
	var hull: float = run.hp
	run.hp = run.max_hp
	events.near_miss.emit("test", Vector3.ZERO)
	events.player_hit.emit(1.0, "test")
	_step(0.5)
	var up: bool = line != "" and _bubble.visible and _bubble.text == line
	_see("H25 a near miss and a hit on a sound hull leave the hello up", up, "bubble '%s'" % _bubble.text)
	var others := [_bubble.open_for_line(false), _bubble.open_for_line(false, true), _bubble.open_for_line(false, true, true),
		_bubble.open_for_first_words(), _may_call(false)]
	_see("H26 and no quiet line may start over it", free and up and not others.has(true), "free before %s, over the hello %s" % [free, others])
	run.hp = hull
	_bubble.stand_down()
	_bubble.hide()


# The whole way in the running game, from the blow to the words.
func _hull(part: float) -> void:
	var events: GameEvents = _game.events
	var run: RunState = _game.run
	run.hp = run.max_hp * part
	events.player_hit.emit(1.0, "test")
	_gone_at_once = not _bubble.visible and not _talk_is_on()


# Who speaks rests between two lines. That rest is no part of this, so it is set here; the second of quiet after a blow stays.
func _rest_of_all(seconds: float) -> void:
	var lines: MomentWatch = _game.ctx.lines
	lines.director._rest = seconds


# Since the phase began.
func _seconds() -> float:
	return float(_frames) / Engine.physics_ticks_per_second


func _word_is_up() -> bool:
	return _bubble.visible and _bubble.text != _first_line


func _picked() -> String:
	var lines: MomentWatch = _game.ctx.lines
	return lines.director.last_pick.get("moment", "")


# The hull is spoken of once in a world: a new run begins for those who speak, and the ball is whole again.
func _forget_the_hull() -> void:
	var lines: MomentWatch = _game.ctx.lines
	lines.director.start_run(1, 1, {})
	var run: RunState = _game.run
	run.hp = run.max_hp
	ClearScreen.now(_game)
	_bubble.hide()


# A beat keeps the hello waiting until the blow lands.
func _hull_under_a_due_hello() -> void:
	ClearScreen.now(_game)
	_beat_reads(true)
	_hello()
	_was_due = not _bubble.visible and not _talk_is_on() and _hello_is_due()
	_hull(0.2)
	_beat_reads(false)


func _hello_is_due() -> bool:
	return _bubble._hello_due == _game.run.stage


func _the_hull_was_told() -> void:
	var said := _picked()
	_see("H27 a hit at low hull ends a hello that is not read yet, and the word about the hull is up soon after", _first_line != "" and _gone_at_once
		and _word_is_up() and said == "low_health" and _seconds() <= HULL_SOON_S,
		"hello '%s', gone %s, '%s' after %.2f s, bubble '%s'" % [_first_line, _gone_at_once, said, _seconds(), _bubble.text])


func _hello_under_warning(line: String) -> void:
	_breathe()
	var mark := Node.new()
	mark.add_to_group(Threat.GROUP)
	root.add_child(mark)
	# The warning is newer than the bubble's last step.
	_hello()
	var early: bool = _bubble.visible
	for i in 20:
		_bubble._process(DT)
		early = early or _bubble.visible
	mark.free()
	for i in 10:
		_bubble._process(DT)
		early = early or _bubble.visible
	_step(0.5)
	_see("H28 a hello does not begin under a warning or right after it, but a breath later", not early and _bubble.visible and _bubble.text == line,
		"early %s, bubble '%s'" % [early, _bubble.text])
	_bubble.stand_down()


# A hello that had to wait too long is over; one that waited less is not.
func _old_hello(line: String) -> void:
	var back: Array[bool] = []
	for waits_s: float in [MossBubble.GREET_FRESH_S - 2.0, MossBubble.GREET_FRESH_S + 2.0]:
		_breathe()
		_hello()
		_bubble._process(DT)
		_beat_reads(true)
		_step(waits_s)
		_beat_reads(false)
		_bubble._process(DT)
		back.append(_bubble.visible and _bubble.text == line)
		_bubble.stand_down()
	_see("H29 a hello held too long is not taken up again, one held less is", back[0] and not back[1], "back %s" % [back])
	_breathe()
	_hello()
	_bubble._process(DT)
	var starts := 1
	for i in 15:
		var mark := Node.new()
		mark.add_to_group(Threat.GROUP)
		root.add_child(mark)
		_step(1.0)
		mark.free()
		_step(2.0)
		if _bubble.visible:
			starts += 1
	_see("H30 warnings one after another do not start it over without end", starts > 1 and starts < 13 and not _talk_is_on(),
		"started %d times" % starts)
	_bubble.stand_down()


# The crew's talk is up or waits its turn.
func _talk_is_on() -> bool:
	return not _bubble._exchange.is_empty()


# The bubble's own calls ask by another way than the lines do.
func _may_call(urgent: bool) -> bool:
	return _bubble._call_may_speak(urgent)


func _see(label: String, ok: bool, detail: String) -> void:
	var _passed := _t.check(label, ok, detail)


func _beat_reads(on: bool) -> void:
	if on:
		_beat.play(BEAT)
	else:
		_beat.stop_all()


func _step(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_bubble._process(DT)


# A ball that stands still while something is done once, so many seconds into the talk.
func _at(when_s: float, what: Callable) -> Callable:
	var done := [false]
	return func(s: float) -> float:
		if s >= when_s and not done[0]:
			done[0] = true
			what.call()
		return 0.0


# How long the crew's talk stays up for a ball whose speed is asked for at every step, at most LONG_S.
func _talk_stands(speed_at: Callable) -> float:
	_bubble.stand_down()
	_bubble.hide()
	_game.ctx.screen_busy.drop_all()
	_hello()
	_bubble._process(DT)
	var was: Vector3 = _game.player.state.velocity
	var up := 0.0
	while _bubble.visible and up < LONG_S:
		_game.player.state.velocity = Vector3(speed_at.call(up), 0.0, 0.0)
		_bubble._process(DT)
		up += DT
	_game.player.state.velocity = was
	_bubble.stand_down()
	_bubble.hide()
	return up


func _plates() -> void:
	var crew := Plates.new()
	_game.add_child(crew)
	var was = _game.ctx.neighbours
	_game.ctx.neighbours = crew
	_bubble.stand_down()
	_game.ctx.screen_busy.drop_all()
	ClearScreen.now(_game)
	_breathe()
	var clear: bool = _bubble.open_for_line(false)
	crew.up = true
	_t.check("P1 no line may begin while the plates are up, a danger call excepted", clear and not _bubble.open_for_line(false)
		and _bubble.open_for_line(true), "clear before %s, plain %s, danger %s" % [clear, _bubble.open_for_line(false), _bubble.open_for_line(true)])
	_hello()
	_bubble._process(DT)
	_t.check("P2 a hello that is due waits", not _bubble.visible, "bubble '%s'" % _bubble.text)
	crew.up = false
	_bubble._process(DT)
	_t.check("P3 and begins when the plates are past", _bubble.visible and _bubble.text != "", "bubble '%s'" % _bubble.text)
	var line: String = _bubble.text
	crew.up = true
	_bubble._process(DT)
	_t.check("P4 a line already up is not taken down", _bubble.visible and _bubble.text == line, "bubble '%s'" % _bubble.text)
	_bubble.stand_down()
	_game.ctx.screen_busy.drop_all()
	_game.ctx.neighbours = was
	crew.queue_free()


func _gap_between_attacks() -> void:
	_bubble.stand_down()
	_game.ctx.screen_busy.drop_all()
	ClearScreen.now(_game)
	_breathe()
	var before: bool = _bubble.open_for_line(false)
	_game.events.fight_phase_changed.emit("gap", 1, 2)
	_bubble._process(DT)
	_game.ctx.screen_busy.fight_over()
	_bubble._process(DT)
	_t.check("G1 no quiet line right after a fight, a danger call excepted", before and not _bubble.open_for_line(false)
		and _bubble.open_for_line(true), "before %s, plain %s, danger %s" % [before, _bubble.open_for_line(false), _bubble.open_for_line(true)])
	_breathe()
	var after: bool = _bubble.open_for_line(false)
	var mark := Node.new()
	mark.add_to_group(Threat.GROUP)
	_game.add_child(mark)
	_bubble._process(DT)
	mark.free()
	_bubble._process(DT)
	_t.check("G2 nor right after a warning on the ground", after and not _bubble.open_for_line(false),
		"a breath after the fight %s, plain %s" % [after, _bubble.open_for_line(false)])
	_breathe()
	_t.check("G3 a breath later it may", _bubble.open_for_line(false), "")


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
# guards: src/ui/moss_bubble.gd _tick_turn
func _greeting_under_warnings() -> void:
	_bubble.stand_down()
	_game.ctx.screen_busy.drop_all()
	ClearScreen.now(_game)
	_breathe()
	_hello()
	_bubble._process(DT)
	var line: String = _bubble.text
	var up: bool = _bubble.visible
	var back: Array[bool] = []
	for warning: int in 3:
		var mark := Node.new()
		mark.add_to_group(Threat.GROUP)
		_game.add_child(mark)
		_bubble._process(DT)
		up = up and not _bubble.visible
		mark.free()
		_breathe()
		back.append(_bubble.visible and _bubble.text == line)
	_t.check("G4 a greeting goes down for a warning and starts over after it", up and back[0], "down for each %s, back %s" % [up, back])
	_t.check("G5 taken down again it is over", not back[1] and not back[2], "back %s" % [back])
	_bubble.stand_down()
	_breathe()
	_hello()
	_bubble._process(DT)
	_warn_and_breathe()
	_press("cl_interact")
	var second: String = _bubble.text
	_warn_and_breathe()
	_t.check("G8 the next line may come back once as well", second != line and second != "" and _bubble.visible and _bubble.text == second, "second '%s', now '%s'" % [second, _bubble.text])


func _warn_and_breathe() -> void:
	var mark := Node.new()
	mark.add_to_group(Threat.GROUP)
	_game.add_child(mark)
	_bubble._process(DT)
	mark.free()
	_breathe()


# guards: src/ui/moss_bubble.gd _visits
func _greets_anew() -> void:
	var memory: Dictionary = _game.ctx.lines.memory
	var was: Dictionary = memory.before
	var place := String(_game.ctx.stages.of(_game.run.stage)["map"])
	var stages: Object = _game.ctx.stages
	var zone := "%d-%d" % [stages.world_of(_game.run.stage), stages.local(_game.run.stage)]
	var said := {}
	for visits: int in 3:
		_bubble.stand_down()
		_game.ctx.screen_busy.drop_all()
		_breathe()
		memory.before = {"runs": 5, "clears": {place: visits}, "deaths": {}}
		_hello()
		_bubble._process(DT)
		said[_bubble.text if _bubble.visible else ""] = true
		if visits == 0:
			var first: Dictionary = LoreRows.ROWS.filter(func(row: Dictionary) -> bool: return row["kind"] == "exchange" and row["zone"] == zone)[0]
			_t.check("G6 a park that was never reached greets with its first words, whatever run it is", _bubble.text.ends_with(String(first["text"])), _bubble.text)
	memory.before = was
	_bubble.stand_down()
	_t.check("G7 three visits are greeted with different words", said.size() == 3 and not said.has(""), "%d openings" % said.size())
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "return_value_discarded")


func _waiting_find() -> void:
	_bubble.stand_down()
	_game.ctx.screen_busy.drop_all()
	ClearScreen.now(_game)
	_breathe()
	var lines = _game.ctx.lines
	lines.notice("opening")
	var before: bool = _bubble.open_for_line(false) and _bubble.open_for_first_words()
	# It asks while a line is still being read, so it waits.
	var busy = _game.ctx.screen_busy
	var reading: Callable = busy.opening_line
	busy.opening_line = func(_starter: bool) -> bool: return true
	busy.may_show("find:test")
	busy.opening_line = reading
	var owed: bool = lines.director.is_waiting("opening") and lines.director.told_of("opening", "sable") == 0
	var plain: bool = _bubble.open_for_first_words() if T.plant_active("--plant-passes-finds") else _bubble.open_for_line(false)
	_t.check("F1 a line waits behind a find that waits, also with a pilot's first words owed",
		before and owed and _game.ctx.screen_busy.card_waiting() and not plain, "before %s, owed %s, plain %s" % [before, owed, plain])
	_t.check("F2 those first words and a danger call do not", _bubble.open_for_first_words() and _bubble.open_for_line(true))
	_game.ctx.screen_busy.drop_all()


# No fight is on, and for a good second none has been.
func _breathe() -> void:
	_game.ctx.screen_busy.fight_over()
	for step in 14:
		_bubble._process(DT)


func _boss_line() -> void:
	var line := _intro("1-2", "brindle", _game.run.class_id())
	_game.events.boss_arena_entered.emit()
	_t.check("B1 the boss's name card introduces them: no written line beside it", not line.is_empty()
			and _game.presentation.introducing(false) and not _showing(line), "bubble '%s'" % _bubble.text)
	_beat.stop_all()
	_game.ctx.screen_busy.drop_all()
	_bubble._process(DT)
	_t.check("B1b the card gone, the boss's line is written", _showing(line), "bubble '%s'" % _bubble.text)
	_press("cl_interact")
	# A written line, with a hello waiting for the card.
	# The arena's fight is over by now: a Warden's line waits for that.
	_game.ctx.screen_busy.fight_over()
	var written := _intro("1-2", "warden")
	_beat.play(BEAT)
	_hello()
	_write_wardens_line()
	_bubble._process(DT)
	var waits: bool = not _bubble.visible and _hello_is_due() and _bubble._intro_queue.size() == 1
	_beat.stop_all()
	_bubble._process(DT)
	var hello_first: bool = _bubble.visible and not _bubble._exchange.is_empty() and _bubble._intro_queue.size() == 1
	_bubble.dismiss_exchange()
	_t.check("B2 an intro waits behind a hello that is waiting its turn, then follows it", waits and hello_first and _showing(written),
		"waited %s, hello first %s, bubble '%s'" % [waits, hello_first, _bubble.text])
	_bubble._end_intro()


@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
# guards: src/ui/hud.gd foe_talks_over
# guards: src/ui/moss_bubble.gd _order_up
# guards: src/ui/moss_bubble.gd _leave_talk
# guards: src/ui/moss_bubble.gd _tick_turn
# guards: src/core/moment_watch.gd notice
# guards: src/core/moment_watch.gd danger_due
# guards: src/ui/moss_bubble.gd _danger_due
# guards: src/ui/moss_bubble.gd _unwarned
func _orders() -> void:
	var hud: Hud = _game.hud
	var line: ObjectiveView = null
	for node in hud.find_children("*", "Control", true, false):
		if node is ObjectiveView:
			line = node
	_bubble.stand_down()
	var busy: ScreenBusy = _game.ctx.screen_busy
	busy.drop_all()
	_beat.stop_all()
	ClearScreen.now(_game)
	_breathe()
	_game.events.fight_phase_changed.emit("test", 1, 2)
	var before: bool = _bubble.open_for_line(false, true)
	line.set_objective("", "Do this", Color.WHITE)
	var order_up := hud.order_up()
	if T.plant_active("--plant-order-deaf"):
		line.set_objective("", "", Color.WHITE)
	_t.check("O1 nobody jokes over the line that says what to do, a danger call excepted",
		before and order_up and not _bubble.open_for_line(false, true) and _bubble.open_for_line(true, true),
		"before %s, order up %s" % [before, order_up])
	line.set_objective("", "", Color.WHITE)
	_t.check("O2 once it is gone they may", _bubble.open_for_line(false, true))
	line.set_objective("", "Do this", Color.WHITE)
	_bubble.say_line("brindle", "Test words.", false, true)
	var talking := busy.showing() == "moss"
	_t.check("O3 while somebody speaks a new order waits, and one that is up already stands",
		talking and hud.foe_talks_over("Do that") and not hud.foe_talks_over("Do this"), "holder '%s'" % busy.showing())
	_t.check("O5 that a job is done never waits", not hud.foe_talks_over("Done", true))
	_bubble.stand_down()
	busy.drop_all()
	_t.check("O4 and comes when they have done", not hud.foe_talks_over("Do that"), "holder '%s'" % busy.showing())
	busy.fight_over()


func _on_the_way() -> void:
	_bubble.stand_down()
	var busy: ScreenBusy = _game.ctx.screen_busy
	busy.drop_all()
	_beat.stop_all()
	ClearScreen.now(_game)
	_game.ctx.carry.ride("test", true)
	_bubble.tell_on_the_way("moss", "Test words.")
	_bubble._process(DT)
	_t.check("R1 a line told on the way is up while riding, though cards are held back",
		busy.held_back() and _bubble.visible and busy.showing() == "moss", "holder '%s'" % busy.showing())
	_bubble.end_of_the_way()
	_t.check("R2 the end of the ride takes it down and frees the card", not _bubble.visible and busy.showing() == "",
		"bubble '%s', holder '%s'" % [_bubble.text, busy.showing()])
	_game.ctx.carry.ride("test", false)
	busy.drop_all()
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access", "return_value_discarded")
