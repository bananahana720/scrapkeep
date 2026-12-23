extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const NextMorning := preload("res://src/ui/next_morning.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const T := preload("res://tests/support/t.gd")

# The page at the end of a run, with keys pressed in quick succession and no frame between them.
#   K1 only the keys the page shows do something, and only the first of them. Esc is not shown and goes to Camp.
#   K2 nothing opens over the loading screen that follows, in any order of two keys and in the order a
#      player found it with three.
#   K3 the gate opens when the next screen stands, and by itself when none ever comes.
#   K4 the page's own key closes it again, and a key on the card's way down only hurries the morning.

const DIR := "user://end_page_keys_test/"
const KEYS := {"N": KEY_N, "C": KEY_C, "K": KEY_K, "Tab": KEY_TAB, "Esc": KEY_ESCAPE, "P": KEY_P, "Space": KEY_SPACE}
const LEADS := {"N": "run", "C": "pilots", "K": "camp", "Esc": "camp", "Tab": "card"}

var _t := T.new("end_page_keys_test")
var _game
var _morning


func _initialize() -> void:
	_run.call_deferred()


func _boot() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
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
	_game.key_gate.set_process(false)
	for i in 3:
		await process_frame


# The game leaves keys alone in a test, so it is a player's for as long as one is pressed.
func _press(code: Key) -> void:
	_game.test_mode = false
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)
	_game.test_mode = true
	_game.bot_driven = false


func _open_gate() -> void:
	_game.key_gate.hold_until(func() -> bool: return true)
	_game.key_gate.step(1.0)


# Camp is not built until the test builds it, so the way there takes a while.
func _to_page() -> void:
	_open_gate()
	if _game.screens.walking():
		_game.screens.stop_walk_for_launch()
	_game.flow.new_run()
	while _morning.busy():
		_morning.step(0.05)
	_game.run.damage(9999.0, "chaser")
	_press(KEY_TAB)
	_game.summary_latched = false


func _where() -> String:
	var over := " under the notes" if _game.notes_held() else ""
	match _game.flow.state_name():
		"summary":
			return ("page" if _morning.phase == NextMorning.PAGE and _game.screens.visible else "card" if _morning.phase == NextMorning.CARD else "nowhere") + over
		"class_select":
			return "pilots" + over
		"title":
			return "camp" + over
	return ("run" if _game.flow.in_play() else _game.flow.state_name()) + over


func _run() -> void:
	await _boot()
	_game.staged_boot_override = true
	_game.flow.launch_from_title(_game.flow.classes[0])
	await process_frame
	_to_page()
	_t.eq("K4 the full page is open", _where(), "page")
	var wrong := PackedStringArray()
	for first in KEYS:
		for second in KEYS:
			if first == second:
				continue
			_to_page()
			_press(KEYS[first])
			_press(KEYS[second])
			var wanted: String = LEADS.get(first, LEADS.get(second, "page"))
			if _where() != wanted:
				wrong.append("%s %s: %s, not %s" % [first, second, _where(), wanted])
	_t.check("K1 K2 two keys in any order do what the first one that leads anywhere says", wrong.is_empty(), "; ".join(wrong))

	_to_page()
	for key in [KEY_P, KEY_ESCAPE, KEY_K, KEY_TAB, KEY_ESCAPE, KEY_P]:
		_press(key)
	_t.eq("K2 nothing lies over the way to Camp", _where(), "camp")
	_t.check("K3 the gate is shut while Camp is not there", _game.key_gate.holding())
	while not _game.camp_hub.build_a_little():
		pass
	_game.staged_boot_override = false
	_game.screens.toggle_camp()
	_t.check("K3 and open when it stands", not _game.key_gate.holding() and _game.screens.walk_live())
	_game.key_gate.hold_until(func() -> bool: return false)
	_game.key_gate.step(_game.key_gate.LONGEST_S + 0.1)
	_t.check("K3 a screen that never comes gives the keys back", not _game.key_gate.holding())

	_to_page()
	_press(KEY_TAB)
	_t.check("K4 the same key closes the page, and the card is back", _where() == "card" and not _game.screens.visible and paused)
	_press(KEY_ESCAPE)
	var spent := 0.0
	while _morning.busy() and spent < 10.0:
		_morning.step(0.02)
		_press(KEY_ESCAPE if int(spent * 50.0) % 2 == 0 else KEY_K)
		spent += 0.02
		if _morning.phase == NextMorning.LIFT:
			break
	_t.check("K4 keys on the card only hurry the morning", _where() == "run" and spent < 1.0 and not _paused_by_menu(), "%s after %.2f s" % [_where(), spent])
	_open_gate()
	_game.screens.stop_walk_for_launch()
	_game.flow.new_run()
	_game.flow.end_run_summary(true)
	_game.summary_latched = false
	_t.check("K1 a won run has its page and no morning card", _game.flow.state_name() == "summary" and _game.flow.run_won and not _morning.busy())
	_press(KEY_ESCAPE)
	_t.eq("K1 Esc on the page of a won run goes to Camp", _where(), "camp")
	BackgroundLoads.settle()
	_game.free()
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	quit(_t.verdict())


func _paused_by_menu() -> bool:
	var menu = _game.get_node_or_null("PauseMenu")
	return menu != null and menu.is_open()
