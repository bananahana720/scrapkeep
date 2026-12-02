extends SceneTree

const Game := preload("res://src/game.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Bindings := preload("res://src/core/bindings.gd")
const MechanicsDiagram := preload("res://src/ui/mechanics_diagram.gd")
const Workshop := preload("res://src/ui/workshop.gd")
const ClassCard := preload("res://src/ui/class_card.gd")
const Screens := preload("res://src/ui/screens.gd")
const PauseMenu := preload("res://src/ui/pause_menu.gd")
const FieldNotes := preload("res://src/ui/field_notes.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("tom_input_rebind_pad_test")
var _game
var _saved := {}
var _saved_device := "key"


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _save_actions(actions: Array[String]) -> void:
	_saved_device = Glyphs.device
	for action in actions:
		if InputMap.has_action(action):
			_saved[action] = InputMap.action_get_events(action).duplicate()


func _restore_actions() -> void:
	Glyphs.device = _saved_device
	for action in _saved:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		for event in _saved[action]:
			InputMap.action_add_event(action, event)


func _rebind_key(action: String, keycode: int) -> void:
	var preserved: Array[InputEvent] = []
	for event in InputMap.action_get_events(action):
		if not (event is InputEventKey or event is InputEventMouseButton):
			preserved.append(event)
	InputMap.action_erase_events(action)
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)
	for event in preserved:
		InputMap.action_add_event(action, event)


func _key_event(keycode: int, pressed := true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	return ev


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_save_actions(["cl_interact", "cl_fire", "cl_consumable", "cl_pause"])
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	await _frames(3)
	var screens = _game.screens
	screens.prologue_enabled = false
	_game.ctx.calm = true

	# 1. Rebound KBM bindings: cl_interact -> Q, cl_fire -> G.
	_rebind_key("cl_interact", KEY_Q)
	_rebind_key("cl_fire", KEY_G)
	_t.eq("rebound cl_interact resolves to key_q", Glyphs.of("interact"), "key_q")
	_t.eq("rebound cl_fire resolves to key_g", Glyphs.of("fire"), "key_g")
	var stake_diag := MechanicsDiagram.new("stake")
	_t.check("MechanicsDiagram stake reflects Q instead of hardcoded E", Array(stake_diag.drawn_words()).has("Q") and not Array(stake_diag.drawn_words()).has("E"), str(stake_diag.drawn_words()))
	stake_diag.free()

	# Prologue button wears live cl_interact glyph and advances on rebound key (Q), rejecting old E.
	screens.prologue_enabled = true
	screens.call("_begin_prologue")
	await _frames(2)
	var next_btn: Button = screens.button_for("prologue_next")
	_t.eq("prologue next wears rebound key_q", next_btn.key, "key_q")
	_t.check("planted stale key_e trap on prologue is false", next_btn.key != "key_e", next_btn.key)
	var before_line: int = screens.prologue_line()
	screens.call("_prologue_input", _key_event(KEY_E))
	_t.eq("old key_e no longer advances rebound prologue", screens.prologue_line(), before_line)
	screens.call("_prologue_input", _key_event(KEY_Q))
	_t.eq("rebound key_q advances prologue", screens.prologue_line(), before_line + 1)
	screens.end_prologue()
	screens.prologue_enabled = false

	# Start a run to inspect live HUD bar, ConsumableSlot, Lore pulse cap, and FieldNotes tabs.
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(4)
	_game.run.add_consumable("spare_spring")
	_game.hud.consumable_slot.set_belt(_game.run.consumables, _game.run.consumable_capacity())
	_game.hud.consumable_slot.queue_redraw()
	await _frames(2)
	_t.check("rebound fire G appears in ability_bar drawn_words", Array(_game.hud.ability_bar.drawn_words()).has("G"), str(_game.hud.ability_bar.drawn_words()))
	_t.eq("KBM consumable prompt reads key_c", Glyphs.consumable(), "key_c")
	_t.eq("KBM notes prompt reads key_tab", Glyphs.notes(), "key_tab")

	# 2. Switch to Gamepad (Glyphs.device = "pad").
	Glyphs.device = "pad"
	_game.hud.call("_sync_glyphs")
	await _frames(2)
	_t.eq("Pad consumable prompt reads key_l3", Glyphs.consumable(), "key_l3")
	_t.eq("Keycap label for key_l3 is L3", Keycap.label("key_l3"), "L3")
	_t.check("Keycap size_of pad_dl is compact square", Keycap.size_of("pad_dl", 28.0).is_equal_approx(Vector2(28.0, 28.0)), str(Keycap.size_of("pad_dl", 28.0)))
	_t.eq("Pad notes prompt reads pad_back", Glyphs.notes(), "pad_back")
	var lore_cap = _game.hud.get("_lore_cap")
	_t.check("HUD lore cap updates to pad_back on pad", lore_cap != null and lore_cap.key == "pad_back", str(lore_cap.key if lore_cap != null else "null"))
	_t.check("AbilityBar drawn_words shows RT trigger on pad instead of LMB", Array(_game.hud.ability_bar.drawn_words()).has("RT"), str(_game.hud.ability_bar.drawn_words()))
	_t.eq("Oct 18 radio veto kept: pad_dd stays on racked active, radio next stays key_period",
		[Glyphs.of("active"), MechanicsDiagram.radio_key("cl_radio_next")], ["pad_dd", "key_period"])

	# Workshop TalkButton & FieldNotes TabStrip reflect pad device cleanly.
	var talk := Workshop.TalkButton.new()
	_t.check("Workshop TalkButton draws Y on pad", Array(talk.drawn_words()).has("Y"), str(talk.drawn_words()))
	_t.check("planted KBM TalkButton trap is false on pad", not Array(talk.drawn_words()).has("T"), str(talk.drawn_words()))
	talk.free()
	_t.check("FieldNotes TabStrip hides keyboard Q/E on pad", not Array(_game.notes.get("_tabs").drawn_words()).has("Q") and not Array(_game.notes.get("_tabs").drawn_words()).has("E"), str(_game.notes.get("_tabs").drawn_words()))

	# 3. Switch back to keyboard for Camp Hub tests, then verify Pad vs KBM Camp station prompts.
	_restore_actions()
	Glyphs.device = "key"
	_game.flow.show_title()
	await _frames(2)
	_game.screen_key(KEY_K)
	await _frames(4)
	var hub = _game.camp_hub
	var settings_pos: Vector3 = hub.zone_position("settings")
	var toward: Vector3 = (hub.root.global_position - settings_pos)
	toward.y = 0.0
	var at: Vector3 = settings_pos + toward.normalized() * 1.5
	at.y = 1.3
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	for i in 5:
		await physics_frame
	_t.eq("KBM settings camp card displays key_s", hub.card_for("settings").key, "key_s")
	Glyphs.device = "pad"
	await _frames(2)
	_t.eq("Pad settings camp card displays pad_a", hub.card_for("settings").key, "pad_a")
	_t.eq("Pad settings confirm_key still resolves KEY_S cleanly", hub.confirm_key(), KEY_S)
	var pet_pos: Vector3 = hub.zone_position("pet")
	var pet_at := Vector3(pet_pos.x, 1.3, pet_pos.z)
	_game.player.reset_to(pet_at)
	_game.player.body().global_position = pet_at
	for i in 5:
		await physics_frame
	_t.check("Planted pet-zone leak guard: promptless pet zone stays silent on pad", not hub.prompts_shown(), str(hub.prompt_words()))
	_game.screen_key(KEY_K)
	await _frames(2)

	# Enter play before testing PauseMenu and FieldNotes.
	Glyphs.device = "kbm"
	_game.screens.prologue_enabled = false
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(4)

	# PauseMenu: rebound cl_pause on KBM, live device swap to pad & back, plus quit-ring safety on empty pad key.
	_rebind_key("cl_pause", KEY_F8)
	var pause_menu = _game.get_node("PauseMenu")
	pause_menu.open()
	await _frames(2)
	_t.check("PauseMenu opened cleanly in play", pause_menu.is_open(), "")
	_t.eq("KBM PauseMenu resume tracks rebound cl_pause", pause_menu.row("resume").key, "key_f8")
	_t.eq("KBM PauseMenu notes displays key_tab", pause_menu.row("notes").key, "key_tab")
	_t.eq("KBM PauseMenu quit displays key_x", pause_menu.row("quit").key, "key_x")
	Glyphs.device = "pad"
	await _frames(2)
	_t.eq("Pad PauseMenu resume displays pad_b", pause_menu.row("resume").key, "pad_b")
	_t.eq("Pad PauseMenu notes displays pad_back", pause_menu.row("notes").key, "pad_back")
	for hidden_id in ["restart", "radio", "breath", "settings", "quit"]:
		_t.eq("Pad PauseMenu clears bogus KBM keycap on %s" % hidden_id, pause_menu.row(hidden_id).key, "")
	pause_menu._quit_held = 0.25
	pause_menu._quit_ring.queue_redraw()
	await _frames(2)
	pause_menu._quit_held = 0.0
	Glyphs.device = "kbm"
	await _frames(2)
	_t.eq("Live PauseMenu restore returns quit key to key_x", pause_menu.row("quit").key, "key_x")
	_t.eq("Live PauseMenu restore returns resume key to key_f8", pause_menu.row("resume").key, "key_f8")
	pause_menu._quit_ring.queue_redraw()
	await _frames(2)
	pause_menu.close()
	await _frames(2)

	# FieldNotes: live device switch while held marks _tabs/_diagram for pad redraw.
	_game.hold_notes(true)
	await _frames(2)
	_t.eq("FieldNotes tracks kbm device when opened", _game.notes._glyph_device, "kbm")
	Glyphs.device = "pad"
	await _frames(2)
	_t.eq("Live FieldNotes device switch updates glyph tracker to pad", _game.notes._glyph_device, "pad")
	_game.hold_notes(false)
	await _frames(2)

	# ClassSelect & Screens: cards pre-dealt under KBM must sync to pad on open and on live device toggle.
	Glyphs.device = "kbm"
	_game.flow.show_title()
	await _frames(2)
	while _game.screens._deal_card():
		pass
	var predealt: Array = _game.screens._deck
	_t.check("Title pre-dealt full class card deck before class_select", predealt.size() == _game.flow.classes.size(), "size %d" % predealt.size())
	_t.eq("Pre-dealt card alt_cap starts as key_l on KBM", predealt[0]._alt_cap.key, "key_l")
	Glyphs.device = "pad"
	_game.flow.open_class_select()
	await _frames(3)
	var deck: Array = _game.screens.class_cards()
	_t.eq("Cold gamepad class_select syncs pre-dealt alt_cap to pad_y", deck[0]._alt_cap.key, "pad_y")
	_t.eq("Cold gamepad class_select syncs pre-dealt bar glyphs to pad", deck[0].key_rows()[0], ["pad_dl", "pad_du", "pad_dr", "pad_lb"])
	_t.eq("Cold gamepad class_select syncs footer glyph to pad_a", String(_game.screens._footer.parts[0].get("cap", "")), "pad_a")
	_t.eq("Cold gamepad class_select footer includes visible start word part", _game.screens._footer.text(), "A start")
	Glyphs.device = "kbm"
	await _frames(2)
	_t.eq("Live class_select switch restores alt_cap to key_l", deck[0]._alt_cap.key, "key_l")
	_t.eq("Live class_select switch restores bar glyphs to keyboard", deck[0].key_rows()[0], ["key_1", "key_2", "key_3", "key_q"])
	_t.eq("Live class_select switch restores footer glyph to key_enter", String(_game.screens._footer.parts[0].get("cap", "")), "key_enter")
	_t.eq("Live class_select switch restores footer text to Enter start", _game.screens._footer.text(), "Enter start")
	Glyphs.device = "pad"
	await _frames(2)
	_t.eq("Live class_select switch back updates alt_cap to pad_y", deck[0]._alt_cap.key, "pad_y")

	_restore_actions()
	_game.free()
	quit(_t.verdict())
