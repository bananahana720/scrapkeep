# smoke: fixed-fps=60
extends SceneTree
# guards: src/ui/screen_busy.gd fighting
# guards: src/ui/hud.gd _name_next _step_cards _physics_process _trim_waiting_names
# guards: src/presentation/flourish_player.gd _has_card

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Parts := preload("res://src/build/parts.gd")
const Hunts := preload("res://src/build/hunts.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const PartName := preload("res://src/ui/part_name.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")

# A long fight is not followed by a row of names over the driving: at most three wait, a fitted tool
# before the parts. A tool's name is never dropped for the limit, the oldest part's is. A retry drops
# them all. Finds with a card of their own are not part of the count.

const GAINED := 5
const PARTS_NAMED := 2
const TOOL := FieldTools.REEL
const WATCH_S := 25.0

var _t := T.new("card_part_names_test")
var _game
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


func _word() -> String:
	var label = _game.hud.part_name
	return label.text if label.visible and label.speaks() else ""


# The names that come up, each once per time it stands.
func _heard(seconds: float) -> Array[String]:
	var heard: Array[String] = []
	var from := _clock
	while _clock < from + seconds:
		var word := _word()
		if word != "" and (heard.is_empty() or heard.back() != word):
			heard.append(word)
		await process_frame
		_clock += _game.get_process_delta_time()
	return heard


# Parts gained until `count` of them have no find card, which leaves the ball to name them.
func _gain(count: int) -> Array[String]:
	var unsaid: Array[String] = []
	for id: String in Parts.rows():
		if unsaid.size() == count:
			break
		if Hunts.pair_of(id) != "" or id in _game.run.parts:
			continue
		_game.run.add_part(id, "drop")
		if not _game.presentation.has_find_card(id):
			unsaid.append(PartName.name_of(id))
	return unsaid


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

	_game.run.parts.clear()
	_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	var unsaid := _gain(GAINED)
	_t.check("planted control: %d parts wait for the ball to name them" % GAINED, unsaid.size() == GAINED, "%s" % [unsaid])
	FieldTools.fit(_game.run, TOOL)
	_game.events.field_tool.emit(TOOL, "fit", _game.player.shown_position())
	await _settle(1.0)
	_t.eq("in the fight no name comes up", _word(), "")
	_game.ctx.screen_busy.fight_over()
	var want: Array[String] = [String(FieldTools.ROWS[TOOL].name)]
	want.append_array(unsaid.slice(GAINED - PARTS_NAMED))
	_t.eq("three are named after it, the tool first, then the newest parts in the order gained", await _heard(WATCH_S), want)

	var shown := _gain(1)
	var from := _clock
	# Parts with a card of their own were gained on the way to this one, and their cards come first.
	while _word() != shown[0] and _clock < from + WATCH_S:
		await _settle(0.05)
	_t.check("planted control: the next part's name stands at the ball", _word() == shown[0],
		"want %s, got '%s', card held by '%s', waiting %s" % [shown[0], _word(), _game.ctx.screen_busy.showing(), _game.ctx.screen_busy.waiting()])
	var was = _game.flow.state
	_game.flow.state = "summary"
	await _settle(PartName.SHOW_SECONDS + 1.0)
	_game.flow.state = was
	_t.eq("a name the screen hid before it was read comes again", await _heard(8.0), shown)

	_game.events.fight_phase_changed.emit("miniboss", 1, 2)
	_t.check("planted control: a part waits again", _gain(1).size() == 1, "")
	_game.events.stage_entered.emit(_game.run.stage, true)
	ClearScreen.now(_game)
	_t.eq("a retry drops the names that waited", await _heard(8.0), [])
	quit(_t.verdict())
