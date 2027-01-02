extends SceneTree
# guards: src/world/contraptions.gd _build_cable
# guards: src/presentation/audio.gd jukebox_flipped
# guards: src/core/class_def.gd all

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Companion := preload("res://src/core/companion.gd")
const Profile := preload("res://src/core/profile.gd")
const Workshop := preload("res://src/ui/workshop.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

# The companion assembly screen (META-6). With --companion-stub on, one piece per family is
# owned at run start. The screen opens from the workshop on the death screen, by M or the
# pad's left bumper, or at a Salvage station during play. Picking seats a piece, a pair of
# two families is accepted in either order. A piece takes the ring of its own family, else an
# empty ring, else the left ring's piece comes out. Keys 1 to 8 pick the pieces as drawn,
# U (pad Y) empties both sockets, and every change writes run.companion as the model's to_dict. The escape corridor seated leaves the next zone's escape ready.
# The same key opens it on the run summary, the title and class select (where it edits the
# profile's companion), never under an overlay or the
# summary guard. Closing it outside play writes the profile, so the next run starts with it.

const BUDGET := 50

var _t := T.new("ui_companion_panel_test")
var _game
var _ws


func _initialize() -> void:
	_game = Game.new()
	_game.table = Game.LAUNCH_TABLE
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# What the model says about a given owned list and seated pair.
func _doc(owned: Array, seated: Array) -> Dictionary:
	var m := Companion.new()
	for id in owned:
		m.acquire(id)
	if not seated.is_empty():
		m.assemble(seated)
	return m.to_dict()


func _escape_ready() -> bool:
	var m := Companion.new()
	return m.from_dict(_game.run.companion) and m.escape_ready()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	var flow = _game.flow
	_ws = _game.get_node("Workshop")
	var panel = _ws.companion_panel
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_t.eq("stub default off", Tuning.new().option("companion_stub"), "off")
	_game.tuning.set_option("companion_stub", "on")
	var profile = _game.ctx.profile
	var all: Array = []
	for p in Companion.PIECES:
		all.append(p["id"])
	# The title, at boot: the profile's pieces.
	_ws.armed = true
	_t.eq("boot on the title", flow.state_name(), "title")
	profile.set_companion(_doc(all, []))
	_game.screens._on_flow_changed("title")
	await _frames(2)
	var room: Vector2 = root.get_visible_rect().size
	var band := Rect2(0.0, 0.0, room.x * 0.5, room.y)
	var previous := 0.0
	var count := 0
	for child in _game.screens._actions.get_children():
		if child is Button and child.visible:
			var rect: Rect2 = child.get_global_rect()
			_t.check("title choice fits beside the pilot", band.encloses(rect), str(rect))
			_t.check("title choices stack without overlap", rect.position.y >= previous, str(rect))
			previous = rect.end.y
			count += 1
	_t.eq("a fresh title has its five choices, with a companion too", count, 5)
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M on the title opens the profile's owned pieces", panel.is_open() and panel.model.owned.size() == Companion.PIECES.size(), "")
	var words: int = WordBudget.count(panel)["hud"]
	_t.check("calm budget on the title", words <= BUDGET, "%d words, budget %d" % [words, BUDGET])
	Push.key(root, KEY_1)
	Push.key(root, KEY_3)
	await _frames(2)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("Esc leaves to the title", not panel.is_open() and flow.state_name() == "title", "state %s" % flow.state_name())
	_t.eq("title edit reaches the profile", profile.companion(), _doc(all, ["primer_coil", "ram_prow"]))
	# Overlays on the title keep M.
	_game.screens.toggle_help()
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M under help opens nothing", not panel.is_open(), "")
	_game.screens.toggle_help()
	_game.screens.toggle_settings()
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M under settings opens nothing", not panel.is_open(), "")
	_game.screens.toggle_settings()
	await _frames(2)
	# An empty profile companion: no button, no panel.
	profile.set_companion({})
	_game.run.companion = {}
	_game.screens._on_flow_changed("title")
	_t.check("empty profile: no panel", not _ws.open_companion(), "")
	# Class select is outside a run too.
	profile.set_companion(_doc(all, []))
	flow.press_start()
	await _frames(2)
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M on class select opens the panel", panel.is_open() and flow.state_name() == "class_select", "state %s" % flow.state_name())
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("Esc leaves to class select", not panel.is_open() and flow.state_name() == "class_select", "state %s" % flow.state_name())
	# The stub grants only into an empty run.companion.
	profile.set_companion({})
	_game.run.companion = {}
	_ws.armed = false
	flow.choose_class(1)
	await _frames(20)
	_ws.armed = true
	var stub := ["primer_coil", "ram_prow", "escape_vent"]
	_t.eq("stub: three pieces owned at run start", _game.run.companion, _doc(stub, []))
	# In play: no way in.
	_t.check("closed in play", not _ws.open_companion() and not panel.is_open(), "state %s" % flow.state_name())
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M in play opens nothing", not panel.is_open(), "")
	# Between attempts: the death screen.
	_game.run.damage(99999.0, "test")
	await _frames(12)
	_t.eq("dead", flow.state_name(), "dead")
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M opens the panel", panel.is_open(), "")
	Push.pad(root, JOY_BUTTON_B)
	await _frames(2)
	_t.check("pad B leaves", not panel.is_open() and flow.state_name() == "dead", "state %s" % flow.state_name())
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	await _frames(2)
	_t.check("pad LB opens the panel", panel.is_open(), "")
	words = WordBudget.count(panel)["hud"]
	_t.check("calm budget", words <= BUDGET, "%d words, budget %d" % [words, BUDGET])
	# Either order.
	Push.key(root, KEY_1)
	Push.key(root, KEY_3)
	await _frames(2)
	var want := _doc(stub, ["primer_coil", "escape_vent"])
	_t.eq("coil then vent", _game.run.companion, want)
	_t.check("escape ready for the next zone", _escape_ready(), "")
	Push.key(root, KEY_U)
	await _frames(2)
	_t.eq("U empties the sockets", _game.run.companion, _doc(stub, []))
	_t.check("no escape unseated", not _escape_ready(), "")
	Push.key(root, KEY_3)
	Push.key(root, KEY_1)
	await _frames(2)
	_t.eq("vent then coil", _game.run.companion, want)
	# A third kind goes in, and the left ring's piece comes out.
	Push.key(root, KEY_2)
	await _frames(2)
	_t.eq("a third kind puts the left ring's piece out", _game.run.companion, _doc(stub, ["primer_coil", "ram_prow"]))
	Push.key(root, KEY_2)
	Push.key(root, KEY_3)
	await _frames(2)
	_t.check("coil and vent again", _game.run.companion == want, str(_game.run.companion))
	# Taking one out.
	Push.key(root, KEY_3)
	await _frames(2)
	_t.eq("a seated piece comes out and the other stays seated", _game.run.companion, _doc(stub, ["primer_coil"]))
	_t.eq("the other stays staged", panel.staged, ["primer_coil"] as Array[String])
	Push.key(root, KEY_2)
	await _frames(2)
	_t.eq("ram then coil", _game.run.companion, _doc(stub, ["primer_coil", "ram_prow"]))
	_t.check("no escape without the corridor", not _escape_ready(), "")
	# Pad: d-pad moves, A picks, Y empties.
	Push.pad(root, JOY_BUTTON_Y)
	await _frames(2)
	_t.eq("pad Y empties", _game.run.companion, _doc(stub, []))
	_t.eq("cursor on the last pick", panel.cursor, 1)
	Push.pad(root, JOY_BUTTON_DPAD_DOWN)
	Push.pad(root, JOY_BUTTON_A)
	Push.pad(root, JOY_BUTTON_DPAD_UP)
	Push.pad(root, JOY_BUTTON_DPAD_UP)
	Push.pad(root, JOY_BUTTON_A)
	await _frames(2)
	_t.eq("pad picks vent and coil", _game.run.companion, want)
	# A family twice, on a run that owns all six.
	panel.close()
	_game.run.companion = _doc(all, [])
	_t.check("reopens with all owned pieces", _ws.open_companion() and panel.model.owned.size() == Companion.PIECES.size(), "")
	await _frames(2)
	_t.check("every row leaves its icon 24 px, the longest name too", panel.icon_room().size() == Companion.PIECES.size() and panel.icon_room().min() >= 24.0, str(panel.icon_room()))
	_check_eight(panel, "at boot size")
	var scale_size: Vector2i = root.content_scale_size
	root.content_scale_size = Vector2i(1231, 692)
	await _frames(3)
	_check_eight(panel, "at 1231x692")
	root.content_scale_size = scale_size
	await _frames(3)
	var buttons: Array[Button] = _piece_buttons(panel)
	var lines: Dictionary = {}
	for i in range(0, buttons.size() - 1, 2):
		if is_equal_approx(buttons[i].global_position.y, buttons[i + 1].global_position.y):
			lines[roundi(buttons[i].global_position.y)] = true
	_t.check("one line for each kind, two pieces to a line", lines.size() == 4, str(lines))
	for code: Key in [KEY_RIGHT, KEY_DOWN, KEY_DOWN, KEY_DOWN]:
		Push.key(root, code)
		await _frames(2)
	_t.check("right and down reach the 8th piece", panel.cursor == 7, str(panel.cursor))
	buttons = _piece_buttons(panel)
	_t.check("the 8th piece has the focus", buttons.size() == 8 and root.gui_get_focus_owner() == buttons[7], str(root.gui_get_focus_owner()))
	var effect: String = Companion.PIECES[7]["effect"]
	var page: Node = panel
	var shown: Array[Node] = page.find_children("*", "Label", true, false)
	_t.check("the 8th piece's effect is shown", shown.any(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text == effect), panel.screen_text())
	await _check_places_and_rings(panel, all)
	var veil_alpha: float = panel._veil.color.a
	_t.check("the veil dims the live scene without hiding it", veil_alpha >= 0.50 and veil_alpha <= 0.70, str(panel._veil.color))
	Push.key(root, KEY_1)
	Push.key(root, KEY_2)
	await _frames(2)
	_t.eq("the other of a kind takes its place", _game.run.companion, _doc(all, ["primer_mesh"]))
	_t.check("no title and no socket text; two marks", not panel.screen_text().contains("COMPANION") and not panel.screen_text().contains("Socket") and panel.socket_icons().size() == 2, panel.screen_text())
	_t.eq("only the second piece staged", panel.staged, ["primer_mesh"] as Array[String])
	Push.key(root, KEY_3)
	await _frames(2)
	_t.eq("a different family fits", _game.run.companion, _doc(all, ["primer_mesh", "ram_prow"]))
	words = WordBudget.count(panel)["hud"]
	_t.check("calm budget with six owned", words <= BUDGET, "%d words, budget %d" % [words, BUDGET])
	# Leaving play closes it, and the companion rides through the retry.
	_game.run.companion = _doc(stub, ["primer_coil", "escape_vent"])
	panel.close()
	_t.check("reopens", _ws.open_companion(), "")
	flow.retry_stage()
	await _frames(3)
	_t.check("retry closes the panel", not panel.is_open() and flow.in_play(), "state %s" % flow.state_name())
	_t.check("closed again in play", not _ws.open_companion(), "")
	_t.check("escape ready in the next attempt", _escape_ready(), "")
	# A run with no companion has nothing to open.
	_game.run.companion = {}
	_game.run.damage(99999.0, "test")
	await _frames(12)
	_t.check("no companion, no panel", not _ws.open_companion(), "")
	# The run summary, after the guard.
	flow.new_run()
	await _frames(5)
	_game.run.companion = _doc(stub, [])
	flow._end_run(false)
	await _frames(5)
	_t.eq("summary", flow.state_name(), "summary")
	# Headless frames outrun the guard's wall-clock seconds; the Guard section below covers it.
	_game.summary_latched = false
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M on the summary opens the panel", panel.is_open(), "")
	Push.key(root, KEY_1)
	Push.key(root, KEY_3)
	await _frames(2)
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("Esc leaves to the summary", not panel.is_open() and flow.state_name() == "summary", "state %s" % flow.state_name())
	_t.eq("summary edit reaches the profile", _game.ctx.profile.companion(), want)
	flow.new_run()
	await _frames(5)
	_t.eq("new run keeps the summary assembly", _game.run.companion, want)
	# The latch: Space (a bound key) held as the summary arrives, and M pressed, opens nothing.
	_hold(KEY_SPACE, true)
	flow._end_run(false)
	await _frames(1)
	_t.check("latch up", _game.summary_latched, "latched %s" % _game.summary_latched)
	Push.key(root, KEY_M)
	await _frames(1)
	_t.check("M under the summary latch opens nothing", not panel.is_open(), "")
	_hold(KEY_SPACE, false)
	_game.summary_latched = false
	_game.ctx.calm = false
	_ws.armed = false
	flow.new_run()
	flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(20)
	_game.run.companion = _doc(stub, [])
	_ws.armed = true
	await _frames(2)
	Push.key(root, KEY_M)
	await _frames(2)
	_t.check("M opens nothing in a run", not panel.is_open() and not _ws.open_companion() and flow.in_play(), "state %s" % flow.state_name())
	_game.queue_free()
	quit(_t.verdict())


# Keys follow the page and not the order of finding, and the rings keep their places.
func _check_places_and_rings(panel: Node, all: Array) -> void:
	# Closing here writes the profile, and later checks read it.
	var shop: Workshop = _ws
	var profile: Profile = _game.ctx.profile
	var kept := profile.companion().duplicate(true)
	panel.call("close")
	_game.run.companion = _doc(Companion.DROP_ORDER, [])
	var _ok := _t.check("opens with the pieces in drop order", shop.open_companion(), "")
	await _frames(2)
	var drawn: Array[Button] = _piece_buttons(panel)
	drawn.sort_custom(func(a: Button, b: Button) -> bool: return a.global_position.x < b.global_position.x if is_equal_approx(a.global_position.y, b.global_position.y) else a.global_position.y < b.global_position.y)
	var names: Array[String] = []
	for button: Button in drawn:
		names.append(button.text)
	var picked: Array[String] = []
	for i in names.size():
		Push.key(root, KEY_U)
		Push.key(root, (KEY_1 + i) as Key)
		await _frames(2)
		var seated: Array = _game.run.companion["sockets"]
		var id: String = seated[0] if seated.size() == 1 else ""
		picked.append(String(Companion.row_of(id).get("name", "")))
	_ok = _t.check("key n picks the nth piece as drawn", names.size() == 8 and picked == names, "picked %s, drawn %s" % [picked, names])
	Push.key(root, KEY_U)
	_pick(panel, "primer_coil")
	_pick(panel, "escape_vent")
	_pick(panel, "primer_mesh")
	_ok = _t.check("the same kind takes the left ring in place", _rings(panel) == _icons(panel, ["primer_mesh", "escape_vent"]), str(_rings(panel)))
	_pick(panel, "escape_rail")
	_ok = _t.check("the same kind takes the right ring in place", _rings(panel) == _icons(panel, ["primer_mesh", "escape_rail"]), str(_rings(panel)))
	_pick(panel, "ram_prow")
	_ok = _t.check("with both full the left ring's piece comes out", _rings(panel) == _icons(panel, ["escape_rail", "ram_prow"]), str(_rings(panel)))
	panel.call("close")
	_ok = _t.check("opens again with both rings full", shop.open_companion(), "")
	await _frames(2)
	var before: Array[String] = _rings(panel)
	_pick(panel, "primer_coil")
	var want: Array[String] = [before[1], _icons(panel, ["primer_coil"])[0]]
	_ok = _t.check("after reopening the left ring's piece comes out", not before.has("") and _rings(panel) == want, "%s then %s" % [before, _rings(panel)])
	panel.call("close")
	profile.set_companion(kept)
	_game.run.companion = _doc(all, [])
	_ok = _t.check("opens again with the rings empty", shop.open_companion(), "")
	await _frames(2)


func _pick(panel: Node, id: String) -> void:
	var model: Companion = panel.get("model")
	panel.call("pick", model.owned.find(id))


func _rings(panel: Node) -> Array[String]:
	return panel.call("socket_icons")


func _icons(panel: Node, ids: Array[String]) -> Array[String]:
	var table: Dictionary = panel.get("PIECE_ICONS")
	var out: Array[String] = []
	for id: String in ids:
		out.append(String(table[id]))
	return out


func _piece_buttons(panel: Node) -> Array[Button]:
	var out: Array[Button] = []
	for node: Node in panel.find_children("*", "Button", true, false):
		if node.get("action") == "piece" and (node as Button).is_visible_in_tree():
			out.append(node as Button)
	return out


func _check_eight(panel: Node, where: String) -> void:
	var plate: Rect2 = (panel.find_child("CompanionPlate", true, false) as Control).get_global_rect()
	var screen: Rect2 = root.get_visible_rect()
	var inside: Array[Button] = _piece_buttons(panel).filter(func(b: Button) -> bool: return plate.encloses(b.get_global_rect()) and screen.encloses(b.get_global_rect()))
	var _ok := _t.check("eight pieces inside the plate and the screen " + where, inside.size() == 8 and screen.encloses(plate), "%d inside, plate %s, screen %s" % [inside.size(), plate, screen])


# Holds or releases a physical key in the Input singleton, as a finger on it would.
func _hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
