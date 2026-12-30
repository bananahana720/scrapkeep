# smoke: timeout=300s
extends SceneTree
# guards: src/ui/hud.gd _name_next_tool _step_cards setup

# A field tool fitted to the ball is named there. The screen holds one card at a time (screen_busy.gd), so
# the name asks for the card and waits its turn: it may come late and is never lost. A name another card
# takes down before its time comes again; one that stood its whole time does not. A tool a retry takes back
# before it was named is not named.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Gear := preload("res://src/core/field_tools.gd")
const PartName := preload("res://src/ui/part_name.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const T := preload("res://tests/support/t.gd")

const OTHER := "test:card"
const WAIT_S := ScreenBusy.SETTLE + 3.0

var _t := T.new("tool_name_waits_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _at_rate(hz)
	Engine.physics_ticks_per_second = 60
	quit(_t.verdict())


func _at_rate(hz: int) -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _pass(1.0)
	ClearScreen.now(_game)
	ClearScreen.hold_ball(_game)
	var busy = _game.ctx.screen_busy
	var reel := String(Gear.ROWS[Gear.REEL].name)
	var bellows := String(Gear.ROWS[Gear.BELLOWS].name)

	busy.claim(OTHER, ScreenBusy.Rank.STAGE)
	_fit(Gear.REEL)
	var early := await _names(WAIT_S)
	_t.check("%d Hz: no name while another card stands" % hz, early.is_empty() and busy.holds(OTHER), "named %s, on screen '%s'" % [early, busy.showing()])
	busy.done(OTHER)
	_t.eq("%d Hz: the tool is named once afterwards" % hz, await _names(WAIT_S + PartName.SHOW_SECONDS), [reel])

	_fit(Gear.BELLOWS)
	var up := await _until_named()
	busy.claim(OTHER, ScreenBusy.Rank.STAGE)
	await process_frame
	_t.check("%d Hz: a higher card takes the name down" % hz, up == bellows and _word() == "", "first '%s', then '%s'" % [up, _word()])
	busy.done(OTHER)
	_t.eq("%d Hz: and it comes again once" % hz, await _names(WAIT_S + PartName.SHOW_SECONDS), [bellows])

	_fit(Gear.REEL)
	_fit(Gear.BELLOWS)
	_t.eq("%d Hz: two tools are named one after the other" % hz, await _names(WAIT_S + 2.0 * PartName.SHOW_SECONDS), [reel, bellows])

	var run = _game.run
	Gear.restore(run, [Gear.BELLOWS])
	run.snapshot(_game.player.ball_position(), Vector3.ZERO, 0.0)
	busy.claim(OTHER, ScreenBusy.Rank.STAGE)
	_fit(Gear.REEL)
	_fit(Gear.BELLOWS)
	await process_frame
	run.restore()
	busy.done(OTHER)
	_t.eq("%d Hz: a tool the retry took back is not named, the kept one is" % hz, await _names(WAIT_S + 2.0 * PartName.SHOW_SECONDS), [bellows])
	_game.free()


func _fit(id: String) -> void:
	Gear.fit(_game.run, id)
	_game.events.field_tool.emit(id, "fit", _game.player.ball_position())


func _word() -> String:
	return _game.hud.part_name.text if _game.hud.part_name.visible and _game.hud.part_name.speaks() else ""


func _pass(seconds: float) -> void:
	var clock := 0.0
	while clock < seconds:
		await process_frame
		clock += _game.get_process_delta_time()


func _until_named() -> String:
	var clock := 0.0
	while clock < WAIT_S and _word() == "":
		await process_frame
		clock += _game.get_process_delta_time()
	return _word()


# Every name that came up within `seconds`, in order. Crew lines and tips have their own tests and stay away here.
func _names(seconds: float) -> Array:
	var out := []
	var last := ""
	var clock := 0.0
	while clock < seconds:
		_game.hud.clear_toasts()
		await process_frame
		clock += _game.get_process_delta_time()
		var word := _word()
		if word != "" and word != last:
			out.append(word)
		last = word
	return out
