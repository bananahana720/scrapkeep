extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LastDay := preload("res://src/core/last_day.gd")
const NextMorning := preload("res://src/ui/next_morning.gd")
const MorningCard := preload("res://src/ui/morning_card.gd")
const AutoPause := preload("res://src/ui/auto_pause.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# The way from the last hit to rolling again, and whether somebody is at the controls. At 60, 90 and 120 Hz:
#   H1 without the window's focus nothing goes on: not the picture, not the card, not the run behind it. With the
#      focus back the time begins again, and the click that brought it back answers nothing.
#   H2 a run that was played is followed by the next one without a key. A run nobody touched is not: its card
#      says which key it waits for and waits. So a ball nobody steers adds no mornings.
#   H3 the page key on the card and on the page is a place to click. The card stands while the pointer is on it,
#      and a click anywhere else goes on.
# Once:
#   H4 a pad lost behind the picture opens the pause menu as soon as the ball could roll.
#   H5 a death with the pause menu open, in a boss arena or while the next park is being built ends in a new run
#      in the first park, with nothing left paused. So does a death in the new run while the card is still in
#      front of it, or fades: it has its own picture and its own morning.
#   H6 every new run hangs its first gift on the hooks again, taken or not, and no card asks for it. With harder
#      shifts unlocked the card that asks for the shift stands behind the morning card: a key there is the
#      morning's alone, and the question is still open when the card has gone.

const DIR := "user://next_morning_hands_test/"
const LONG_S := 20.0

var _t := T.new("next_morning_hands_test")
var _game
var _morning
var _dt := 1.0 / 60.0
var _hz := ""


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.bot_driven = false
	_game.table = "park"
	_game.run_store_path = DIR + "run.json"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_morning = _game.next_morning
	_morning.enabled = true
	_morning.set_process(false)
	await _frames(3)
	SimClock.ticks = false
	_game.flow.launch_from_title(_game.flow.classes[0])
	await _frames(3)
	for hz in [60, 90, 120]:
		_dt = 1.0 / hz
		_hz = "at %d Hz " % hz
		await _focus()
		await _nobody()
		await _pointer()
	_hz = ""
	await _pad()
	await _odd_deaths()
	await _gift()
	BackgroundLoads.settle()
	_game.free()
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(what: String, ok: bool, detail := "") -> void:
	_t.check(what.insert(3, _hz), ok, detail)


func _press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _point(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = Vector2.ONE
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = down
		root.push_input(event, true)


func _window(has_focus: bool) -> void:
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN if has_focus else MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)


# Steps until `done` is true, and says how long that took.
func _until(done: Callable, longest := LONG_S) -> float:
	var spent := 0.0
	while spent < longest and not done.call():
		_morning.step(_dt)
		spent += _dt
	return spent


func _wait(seconds: float) -> void:
	_until(func(): return false, seconds)


func _on_card() -> bool:
	return _morning.phase == NextMorning.CARD


func _started() -> bool:
	return _game.flow.in_play()


func _over() -> bool:
	return not _morning.busy()


func _die(played: bool) -> void:
	if played:
		_press(KEY_W)
	_game.run.damage(9999.0, "chaser")
	await _frames(1)


func _focus() -> void:
	await _die(true)
	var run: String = _game.run.run_id
	var mornings := LastDay.mornings(_game.ctx.profile)
	_wait(1.0)
	_window(false)
	_wait(LONG_S)
	_check("H1 the picture stays while the window is away", _morning.phase == NextMorning.HELD and paused and _game.run.run_id == run)
	_window(true)
	_click(Vector2(400.0, 300.0))
	var picture := _until(_on_card)
	_check("H1 back again it holds for its whole time, whatever was clicked", absf(picture - NextMorning.HOLD_S) < 0.05, "%.2f s" % picture)
	_wait(NextMorning.COVER_S + 0.3)
	_window(false)
	_wait(LONG_S)
	_check("H1 the card stays too", _on_card() and _morning.holding() and _game.run.run_id == run)
	_window(true)
	_until(_started)
	_check("H1 back again the run starts by itself", _started() and _game.run.run_id != run)
	_window(false)
	_wait(LONG_S)
	_check("H1 a run that was just built waits behind the card, without a menu", _on_card() and _game.player.frozen() and not _game.get_node("PauseMenu").is_open())
	_window(true)
	var rest := _until(func(): return _morning.phase == NextMorning.LIFT)
	_check("H1 and rolls when the card had its time again", rest > 1.0 and rest <= NextMorning.CARD_S and not _game.player.frozen(), "%.2f s" % rest)
	_until(_over)
	_check("H1 all that was one morning", LastDay.mornings(_game.ctx.profile) == mornings)
	_window(false)
	_check("H1 in play the pause menu opens as ever", _game.get_node("PauseMenu").is_open() and paused)
	_window(true)
	_game.get_node("PauseMenu").close()


func _nobody() -> void:
	await _die(true)
	var alone := _until(_over)
	_check("H2 a played run is followed by the next without a key", _started() and alone < 5.0, "%.2f s" % alone)
	await _die(false)
	var run: String = _game.run.run_id
	var mornings := LastDay.mornings(_game.ctx.profile)
	_wait(LONG_S * 3.0)
	_check("H2 a run nobody touched is not", _on_card() and _morning.card.waits and _game.run.run_id == run and LastDay.mornings(_game.ctx.profile) == mornings)
	_press(KEY_SPACE)
	_until(_over)
	_check("H2 a key goes on", _started() and _game.run.run_id != run and not _morning.card.waits)
	await _die(false)
	_wait(LONG_S)
	_check("H2 the key on the card does not count as playing", _on_card() and not _started())
	_press(KEY_SPACE)
	_until(_started)
	_check("H2 the card still covers the run that was just built", _started() and _on_card())
	_press(KEY_SPACE)
	_until(_over)
	await _die(false)
	_wait(LONG_S)
	_check("H2 nor does a key on the card that covers the new run", _on_card() and not _started())
	_press(KEY_SPACE)
	_until(_over)
	_point(Vector2(300.0, 300.0))
	await _die(false)
	_until(_over)
	_check("H2 looking around with the mouse does", _started())


func _pointer() -> void:
	var screen: Vector2 = root.get_visible_rect().size
	var page := MorningCard.frame(screen) * MorningCard.page_key_spot("Page").get_center()
	var back := MorningCard.frame(screen) * MorningCard.page_key_spot("Back").get_center()
	await _die(true)
	_until(_on_card)
	_wait(0.4)
	_point(page)
	_wait(LONG_S)
	_check("H3 the card stands while the pointer is on the page key", _on_card() and _morning.card.page_lit and not _started())
	_click(page)
	_check("H3 a click there opens the page", _morning.phase == NextMorning.PAGE and _game.screens.visible)
	_wait(1.0)
	_game.summary_latched = false
	_click(back)
	_check("H3 and a click on the same place closes it", _on_card() and not _game.screens.visible, "phase %d" % _morning.phase)
	_point(screen * 0.5)
	_click(screen * 0.5)
	var on := _until(_started)
	_check("H3 a click elsewhere goes on", _started() and on < 1.0, "%.2f s" % on)
	_until(_over)


func _pad() -> void:
	var auto = _game.get_node("AutoPause")
	var menu = _game.get_node("PauseMenu")
	await _die(true)
	_game.last_device = "pad"
	auto.pad_changed(0, false)
	await _frames(3)
	_check("H4 a pad lost behind the picture is remembered", auto.owed() and not menu.is_open())
	_until(_over)
	await _frames(2)
	_check("H4 and the menu opens when the ball could roll", menu.is_open() and menu.note_text() == AutoPause.PAD_LOST and paused)
	menu.close()
	_game.last_device = "kbm"


func _odd_deaths() -> void:
	var menu = _game.get_node("PauseMenu")
	_press(KEY_W)
	menu.open()
	_game.run.damage(9999.0, "chaser")
	await _frames(1)
	_check("H5 a death takes the pause menu away and the picture holds", not menu.is_open() and _morning.phase == NextMorning.HELD and paused)
	_ends_well("with the pause menu open")
	_press(KEY_W)
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	_game.flow.enter_boss(Vector3.ZERO)
	_check("H5 this is the arena", _game.flow.state_name() == "boss")
	await _die(true)
	_check("H5 an arena is no place in a park", LastDay.last_place(_game.ctx.profile).get("map", "?") == "")
	await _first_park()
	_ends_well("in a boss arena")
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await _die(true)
	_check("H5 the first park is being built", _game.ctx.terrain.under_way(1))
	_ends_well("while the park was being built")
	await _dies_again("behind the card", _started, NextMorning.CARD)
	await _dies_again("while the card fades", func(): return _morning.phase == NextMorning.LIFT, NextMorning.LIFT)


func _gift() -> void:
	var racks = _game.build.racks
	_check("H6 the gift of a new run hangs and no card asks for it", racks.gift_waits() and not _game.flow.start_pick_open())
	await _die(true)
	_until(_over)
	_check("H6 left hanging, it hangs again in the next run", racks.gift_waits() and not _game.flow.start_pick_open() and not paused)
	_check("H6 a gift can be taken", _game.run.take_start_pick(0) and not racks.gift_waits())
	await _die(true)
	_until(_over)
	_check("H6 taken, a new one hangs in the next run", racks.gift_waits() and not _game.flow.start_pick_open() and not paused)

	_game.ctx.profile.earn("first_win", 1.0)
	_game.get_node("Workshop").armed = true
	await _die(true)
	_until(_started)
	var ask = _game.flow.start_card
	_check("H6 the shift is asked for behind the morning card", _on_card() and ask.showing() and _game.flow.shift_open())
	var shift: int = _game.run.selected_run_tier()
	for key in [KEY_RIGHT, KEY_ENTER, KEY_2]:
		_press(key)
	_check("H6 keys on the morning card do not answer it", _game.flow.shift_open() and _game.run.selected_run_tier() == shift and _on_card())
	_until(_over)
	_check("H6 it is open when the morning card has gone", ask.showing() and ask.wants_pointer() and paused and not _game.player.frozen())
	ask.tier_requested.emit(1)
	_check("H6 the answer closes it and the gift still hangs", not ask.showing() and not paused and _game.run.selected_run_tier() == 1 and racks.gift_waits())
	await _die(true)
	_until(_started)
	_until(_over)
	ask.tier_requested.emit(0)
	_ends_well("on a harder shift")
	_game.get_node("Workshop").armed = false


func _dies_again(how: String, there: Callable, phase: int) -> void:
	await _die(true)
	_until(there)
	var run: String = _game.run.run_id
	var mornings := LastDay.mornings(_game.ctx.profile)
	_check("H5 the new run stands %s" % how, _started() and _morning.phase == phase)
	await _die(true)
	_check("H5 a death %s holds its own picture" % how, _morning.phase == NextMorning.HELD and _morning.holding() and paused
		and not _game.screens.visible and root.canvas_cull_mask == NextMorning.PICTURE_BIT, "phase %d, page %s" % [_morning.phase, _game.screens.visible])
	_ends_well(how)
	_check("H5 and a death %s is a morning of its own" % how, _game.run.run_id != run and LastDay.mornings(_game.ctx.profile) == mornings + 1)


func _first_park() -> void:
	for i in 6000:
		if not _game.ctx.terrain.under_way(1):
			return
		await process_frame


func _ends_well(how: String) -> void:
	_until(_over)
	_check("H5 a death %s ends in a new run that moves" % how, _game.flow.in_stage() and _game.run.stage == 1 and not paused
		and not _game.player.frozen() and _game.hud.visible and root.canvas_cull_mask == NextMorning.ALL_LAYERS,
		"%s, stage %d, paused %s" % [_game.flow.state_name(), _game.run.stage, paused])
