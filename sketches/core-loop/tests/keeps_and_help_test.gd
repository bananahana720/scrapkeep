extends SceneTree

const Continued := preload("res://tests/support/continued_run.gd")
const Flow := preload("res://src/core/flow.gd")
const FieldNotes := preload("res://src/ui/field_notes.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")

# Before a player quits, the pause menu says what is kept and where the run goes on, and the title says it again beside
# Continue. Both sentences are held against what Continue then does. And Help opens in the middle of a run, explains
# the words the park writes, and goes back the way it came.
# --plant-silent hides the line in the menu; --plant-silent-title puts a page over the one on the title.

var _t := T.new("keeps_and_help_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "keeps_and_help_test")
	_run.call_deferred()


func _menu():
	return _c.game.get_node("PauseMenu")


# What the open menu says before anything in it was pressed.
func _asked() -> String:
	_menu().open()
	if T.plant_active("--plant-silent"):
		_menu().row("quit").get_parent().hide()
	var said: String = _menu().kept_text()
	_t.check("nothing was asked for yet", _menu().is_open() and _menu().armed() == "")
	_menu().close()
	return said


func _title_says() -> String:
	_c.game.flow.show_title()
	await _c.frames(2)
	if T.plant_active("--plant-silent-title"):
		_c.game.screens.toggle_help()
		await _c.frames(2)
	_t.check("the title offers Continue", _c.game.screens.button_for("continue") != null)
	return _c.game.screens.refusal_text()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	await _c.start(1)
	var entrance: Vector3 = _c.game.run.snapshot_value("entry_position")
	var from_entrance := "%s %s" % [Flow.KEPT_ALL, Flow.ON_FROM_ENTRANCE]
	var from_shop := "%s %s" % [Flow.KEPT_ALL, Flow.ON_FROM_SHOP]

	_c.game.run.add_cogs(321)
	var cogs: int = _c.game.run.cogs
	await _c.roll_to(entrance + Vector3(0.0, 1.0, -60.0))
	_t.eq("the menu says what is kept and where it goes on", _asked(), from_entrance)
	_c.game.flow.keep_now()
	_t.eq("the title says the same", await _title_says(), from_entrance)
	_t.check("Continue", await _c.again())
	_t.eq("everything earned is kept", _c.game.run.cogs, cogs)
	_t.check("it goes on from the entrance", _c.game.player.ball_position().distance_to(entrance) < 3.0, str(_c.game.player.ball_position()))

	await _c.built()
	var shop: Vector3 = _c.game.ctx.terrain.drop_point(entrance.x, entrance.z - 25.0, 1.0)
	await _c.roll_to(shop)
	_c.game.events.world_fact.emit(Flow.FORGE_SOLD, shop)
	_t.eq("after buying, the menu names that place", _asked(), from_shop)
	_c.game.flow.keep_now()
	_t.eq("and so does the title", await _title_says(), from_shop)
	_t.check("Continue after buying", await _c.again())
	_t.check("it goes on from there", _c.game.player.ball_position().distance_to(shop) < 4.0, "%s, bought at %s" % [_c.game.player.ball_position(), shop])

	var flow = _c.game.flow
	var state: int = flow.state
	flow.state = flow.BOSS
	_t.check("in a big fight it says that the fight starts again", _asked().begins_with(Flow.KEPT_BEFORE_FIGHT))
	flow.state = state
	var store = flow.store
	flow.store = null
	_t.eq("a run that is not saved says so", _asked(), Flow.KEPT_NONE)
	flow.store = store

	await _help()
	_c.close()
	for i in 2:
		await process_frame
	quit(_t.verdict())


func _help() -> void:
	var menu = _menu()
	menu.open()
	Push.key(root, KEY_H)
	await _c.frames(2)
	var help = menu.help_page()
	_t.check("H opens Help over the paused run", menu.help_open() and help.is_visible_in_tree() and paused and help.diagram.visible)
	help.page_button.pressed.emit()
	await _c.frames(2)
	for id in ["double", "trick"]:
		_t.check("Help explains \"%s\"" % id, help.words[id].is_visible_in_tree())
	_t.eq("it explains the words as the park writes them", ["double", "trick"].map(func(id): return help.words[id].parts[0]["say"]),
		["Double cogs", "Rolling Tide"])
	_t.check("the page of words keeps the budget of the rules page", WordBudget.words_in(" ".join(help.words.values().map(func(line): return line.text()))) <= 40)
	var tools: Dictionary = help.tools
	_t.eq("each tool of this pilot has its line", tools.keys(), ["weapon", "special", "line", "active"])
	_t.check("with the key that picks it and what it does", tools["special"].is_visible_in_tree()
		and tools["special"].parts[0].get("cap", "") == "key_2" and tools["special"].text().ends_with("Blast all around you"), tools["special"].text())
	_t.eq("the third works through the hook, so it has two keys", tools["line"].parts.filter(func(part): return part.has("cap")).map(func(part): return part["cap"]), ["key_3", "key_rmb"])
	var caps := func() -> Array: return ["weapon", "line", "active"].map(func(slot): return help.tools[slot].parts[0]["cap"]) + [help.words["heavy"].parts[0]["cap"]]
	var on_keys: Array = caps.call()
	Glyphs.device = "pad"
	await _c.frames(2)
	_t.check("a pad taken up meanwhile changes every line's keys", caps.call().all(func(cap): return cap.begins_with("pad_")), str(caps.call()))
	Glyphs.device = "kbm"
	await _c.frames(2)
	_t.eq("and the keyboard brings them back", caps.call(), on_keys)
	_t.eq("the keyboard keeps its plain words and calls the tools tools", ["key_1", "key_2", "key_3", "key_f", "key_shift", "key_ctrl"].map(help.diagram.label_of), ["tool", "tool", "tool", "tool", "boost", "brake/slam"])
	_t.eq("and all of it fits its keys", help.diagram.text_fit_issues(), [] as Array[String])
	Push.key(root, KEY_ESCAPE)
	_t.check("Escape goes back to the keys", menu.help_open() and help.page == 0)
	var was: Array[InputEvent] = InputMap.action_get_events("cl_radio_next")
	var other := InputEventKey.new()
	other.physical_keycode = KEY_J
	InputMap.action_erase_events("cl_radio_next")
	InputMap.action_add_event("cl_radio_next", other)
	Push.key(root, KEY_H)
	_t.check("H closes it, with the menu still open", not menu.help_open() and menu.is_open() and menu.focused_id() == "help" and menu.row("quit").is_visible_in_tree())
	menu.press("help")
	_t.check("the keys are the ones set now", help.rules["radio"].parts.any(func(part): return part.get("cap", "") == "key_j"), str(help.rules["radio"].parts))
	InputMap.action_erase_events("cl_radio_next")
	for event in was:
		InputMap.action_add_event("cl_radio_next", event)
	menu.close()
	_t.check("closing the menu closes Help and lets the game run", not menu.help_open() and not paused)
	menu.open()
	_t.check("and it opens on its rows again", menu.row("resume").is_visible_in_tree() and not menu.help_open())
	for index in help.pages():
		menu.press("help")
		help.show_page(index)
		_t.check("page %d of Help shows the key back to the game" % index, help.resume.is_visible_in_tree() and help.resume.key == "key_p", help.resume.key)
		Push.key(root, KEY_P)
		_t.check("and one press of it goes there", not menu.is_open() and not menu.help_open() and not paused)
		menu.open()
	menu.close()
