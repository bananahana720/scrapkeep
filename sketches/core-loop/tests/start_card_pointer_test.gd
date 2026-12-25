extends SceneTree

const Intent := preload("res://src/movement/intent.gd")
const KeyGate := preload("res://src/ui/key_gate.gd")
const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const T := preload("res://tests/support/t.gd")

# The stage 1 start-pick card and the mouse (w22 first-timer red team edge 3), driven as a player.
# A launched game shows the card only in the run's briefing, paused, before the ball rolls (ruling cl;
# ui_workshop_pick_test plays that). The fresh and rung cases here drive the card as flow shows it
# without the workshop's hold, which only a test game reaches now:
# every event goes through Input.parse_input_event to the real input chain (game.gd, the card, the
# pause menu, the workshop's per-frame sync). Headless cannot capture a mouse, so PointerGame keeps
# the capture flag game.gd asks for and reads it back; everything past that flag is the real code.
# - fresh profile (no rung to choose): a click captures with the card up, mouse motion turns the
#   camera, Esc opens the pause menu and the card takes nothing under it, 1 takes the pick;
# - a rung unlocked: the card frees the cursor while the tier is open (motion does not turn the
#   camera, a click does not recapture), Esc, P and pad Start open the pause menu over the tier
#   choice and close it again with the cursor left free for the tier (w23 cautious red team watch 3),
#   and engaging stage 1's Warden gives look back;
# - the run summary: Esc and K go to the camp, and nothing quits (w23 cautious watch 4); under the summary's
#   input latch they do nothing.
# Real pointer capture on a desktop is a hands-on check (alpha-status/sitting-watch-list.md).

class PointerGame extends "res://src/game.gd":
	var captured := false
	var grabs := 0
	var quits := 0

	func _quit() -> void:
		quits += 1

	func capture_mouse(capture: bool) -> void:
		captured = capture
		if capture:
			grabs += 1

	func mouse_captured() -> bool:
		return captured


var t := T.new("start_card_pointer_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = PointerGame.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await _fresh()
	await _hush()
	await _rung()
	await _summary()
	game.keyboard = Intent.Keyboard.new()
	game.keyboard.tuning = game.tuning
	game.player.source = game.keyboard
	await _rung_page()
	await _stacked()
	await _freed_briefed()
	game.free()
	# What the park put away as it left goes with the next frame.
	await _frames(2)
	quit(t.verdict())


func _profile(won: bool):
	var p := Profile.new("user://start_card_pointer_test/unused.json")
	p.load_profile()
	p.can_save = false
	if won:
		p.earn("first_win", 1.0)
	return p


# A new run at stage 1 with the card up, played as a human from here on.
func _begin(won: bool) -> void:
	game.ctx.profile = _profile(won)
	game.ctx.calm = true
	game.flow._begin_run(ClassDef.all()[0])
	game.test_mode = false
	game.bot_driven = false
	game.flow.show_start_card()
	if not won:
		# Where a rack stands the gift hangs on it and no card comes. The card is for a map without one.
		t.check("no card while the gift hangs on a rack", game.build.racks.gift_waits() and not game.flow.start_card.showing())
		game.build.racks.clear()
		game.flow.show_start_card()
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _frames(2)


func _key(code: int) -> InputEventKey:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	key.physical_keycode = code
	return key


func _click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	# Off the card (it spans the top band): where a player clicks to take the camera.
	click.position = Vector2(800.0, 700.0)
	click.global_position = click.position
	return click


func _motion() -> InputEventMouseMotion:
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(60.0, 0.0)
	move.position = Vector2(860.0, 700.0)
	move.global_position = move.position
	return move


func _fresh() -> void:
	await _begin(false)
	var card = game.flow.start_card
	t.check("fresh: the card is up and wants no pointer", card.showing() and not card.wants_pointer())
	t.check("fresh: the card holds no menu", not game.get_meta("menu_held", false))
	game.captured = false
	await _send(_click())
	t.check("fresh: a click takes the camera with the card up", game.captured)
	var yaw: float = game.camera.yaw
	await _send(_motion())
	t.check("fresh: mouse motion turns the camera with the card up", not is_equal_approx(game.camera.yaw, yaw), "yaw %.4f -> %.4f" % [yaw, game.camera.yaw])
	var menu = game.get_node_or_null("PauseMenu")
	t.check("fresh: the pause menu exists", menu != null)
	await _send(_key(KEY_ESCAPE))
	t.check("fresh: Esc opens the pause menu over the card", menu != null and menu.is_open() and card.showing())
	await _send(_key(KEY_1))
	t.check("fresh: 1 under the pause menu takes nothing", String(game.run.start_pick.get("taken", "")) == "" and card.showing())
	if menu != null and menu.is_open():
		menu.close()
		await _frames(2)
	t.check("fresh: the pause menu closes", menu != null and not menu.is_open())
	var first: String = String(game.run.start_pick_options()[0])
	await _send(_key(KEY_1))
	t.eq("fresh: 1 takes the first pick", String(game.run.start_pick.get("taken", "")), first)
	t.check("fresh: the card goes and look stays", not card.showing() and game.captured)


func _pad(button: int) -> InputEventJoypadButton:
	var press := InputEventJoypadButton.new()
	press.pressed = true
	press.button_index = button
	return press


# The briefing hushes the fight's words as the kit pick does (a frozen hit number hung over the
# start card), and the two holds are counted so neither one's release undoes the other's.
func _hush() -> void:
	await _begin(false)
	var ws = game.get_node("Workshop")
	var hud = game.hud
	ws.armed = true
	hud.damage_numbers.add("k", 37.0, Vector2(640.0, 400.0), "arc", "player")
	await _frames(3)
	t.check("b1 the briefing holds the game", ws.briefing() and get_root_paused())
	t.check("b1 a hit number is hidden while the briefing holds", not hud.damage_numbers.is_visible_in_tree() and hud._quiet)
	game.flow.take_start_pick(0)
	await _frames(3)
	t.check("b1 after the start tile the HUD is not quiet and the number can show", not hud._quiet and hud.damage_numbers.is_visible_in_tree())
	# A kit pick opened over a start card and closed again.
	await _begin(false)
	ws.armed = true
	await _frames(3)
	var tree = game.player.tree
	tree.open_checkpoint()
	await _frames(3)
	t.check("b2 the kit pick is up over the start card", ws.pick.is_open() and hud._quiet)
	ws.close_pick()
	await _frames(3)
	t.check("b2 quiet holds after the pick closes, while the briefing lasts", ws.briefing() and hud._quiet, "briefing %s, quiet %s" % [ws.briefing(), hud._quiet])
	game.flow.take_start_pick(0)
	await _frames(3)
	t.check("b2 quiet ends with the briefing", not hud._quiet)
	ws.armed = false
	tree.pick(String(tree.offered(tree.class_id, 1)[0]["id"]))
	await _frames(2)


# A workshop that leaves the tree while briefed gives its hold back. Last, since the game needs
# its workshop.
func _stacked() -> void:
	await _begin(false)
	game.flow.take_start_pick(0)
	var ws = game.get_node("Workshop")
	ws.armed = true
	for press in [_key(KEY_TAB), _pad(JOY_BUTTON_BACK)]:
		await _send(press)
		t.check("Holding notes pauses the run", game.notes_held() and paused)
		if press is InputEventKey:
			game.player.tree.open_checkpoint()
		else:
			ws.open_pick()
		await _frames(3)
		t.check("A pick can arrive under held notes", ws.pick.is_open() and game.notes_held())
		var release: InputEvent = press.duplicate()
		release.pressed = false
		await _send(release)
		t.check("Releasing notes leaves the pick in control", not game.notes_held() and ws.pick.is_open()
			and paused and game.menu_held() and not game.keyboard.enabled)
		await _send(_key(KEY_ESCAPE))
		t.check("Leaving the last screen gives control back", not ws.pick.is_open() and not paused
			and not game.menu_held() and game.keyboard.enabled and game.captured)
	game.freeze_for_dev(true)
	ws.open_pick()
	await _send(_key(KEY_ESCAPE))
	t.check("Closing a pick keeps a frozen run paused", not ws.pick.is_open() and paused)
	game.freeze_for_dev(false)
	ws.armed = false
	game.test_mode = true


# The page of a launched game that asks only how hard the run is: its keys are written on it, and Escape goes on as
# Enter does, with the rung the row stands on.
func _rung_page() -> void:
	for way in [["Enter", [KEY_ENTER], 0], ["Escape", [KEY_ESCAPE], 0], ["D, then Enter", [KEY_D, KEY_ENTER], 1], ["D, then Escape", [KEY_D, KEY_ESCAPE], 1]]:
		game.test_mode = true
		await _begin(true)
		game.run.run_tier = 0
		var ws = game.get_node("Workshop")
		ws.armed = true
		game.flow.show_start_card()
		await _frames(3)
		var card = game.flow.start_card
		t.check("%s: the page asks only how hard it is" % way[0], ws.briefing() and card.showing() and card.tiles().is_empty() and paused)
		t.check("%s: its button shows the key" % way[0], card.go_button != null and card.go_button.is_visible_in_tree() and card.go_button.key == "key_enter")
		t.check("%s: it says that this is the normal game" % way[0], RunTier.NORMAL in card.drawn_words(), str(card.drawn_words()))
		for code: Key in way[1]:
			await _send(_key(code))
		t.check("%s goes on" % way[0], not card.showing() and not paused and not game.get_node("PauseMenu").is_open())
		t.eq("%s: with the rung of the row" % way[0], game.run.selected_run_tier(), way[2])
		ws.armed = false
	game.run.run_tier = 0


func _freed_briefed() -> void:
	await _begin(false)
	var ws = game.get_node("Workshop")
	var hud = game.hud
	ws.armed = true
	await _frames(3)
	t.check("b3 setup: briefed", ws.briefing() and hud._quiet)
	ws.queue_free()
	await _frames(3)
	t.check("b3 a workshop freed while briefed leaves the HUD not quiet", not hud._quiet, "quiet %s" % hud._quiet)
	t.check("Removing the last open workshop restores control", not paused and not game.menu_held() and game.keyboard.enabled)


func get_root_paused() -> bool:
	return paused


func _rung() -> void:
	game.test_mode = true
	await _begin(true)
	var card = game.flow.start_card
	t.check("rung: the open tier wants the pointer", card.showing() and card.wants_pointer())
	t.check("rung: the cursor is free and the menu held", not game.captured and game.get_meta("menu_held", false))
	await _send(_click())
	t.check("rung: a click does not take the cursor from the card", not game.captured)
	var yaw: float = game.camera.yaw
	await _send(_motion())
	t.check("rung: the free cursor does not turn the camera", is_equal_approx(game.camera.yaw, yaw))
	var grabs: int = game.grabs
	var menu = game.get_node("PauseMenu")
	for toggle in [["Esc", _key(KEY_ESCAPE)], ["P", _key(KEY_P)], ["pad Start", _pad(JOY_BUTTON_START)]]:
		grabs = game.grabs
		await _send(toggle[1])
		t.check("rung: %s opens the pause menu over the tier choice" % toggle[0], menu.is_open() and card.showing() and card.wants_pointer())
		t.check("rung: the pause menu holds the tree (%s)" % toggle[0], paused and game.pause_toggled())
		await _send(_key(KEY_1))
		t.check("rung: 1 under the pause menu takes nothing (%s)" % toggle[0], String(game.run.start_pick.get("taken", "")) == "" and card.showing())
		await _send(toggle[1])
		t.check("rung: %s closes the pause menu" % toggle[0], not menu.is_open() and not paused)
		t.check("rung: closing the pause menu leaves the cursor free for the tier (%s)" % toggle[0],
			not game.captured and game.get_meta("menu_held", false) and card.wants_pointer())
		t.eq("rung: pause over the tier never grabs the cursor (%s)" % toggle[0], game.grabs, grabs)
	t.eq("rung: pausing over the tier quits nothing", game.quits, 0)
	# A click on a tier button with pause open: pause's root takes it, and the card's route refuses a press
	# that gets through anyway.
	var tier_button: Button = card.tier_button(1)
	t.check("rung: the card shows a Tier 1 button", tier_button != null)
	if tier_button != null:
		await _send(_key(KEY_P))
		t.check("rung: P opens the pause menu for the tier click", menu.is_open())
		var at := tier_button.get_global_rect().get_center()
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = at
		down.global_position = at
		var up := down.duplicate()
		up.pressed = false
		await _send(down)
		await _send(up)
		t.eq("rung: a real click on a tier under the pause menu reaches nothing", game.run.selected_run_tier(), 0)
		tier_button.pressed.emit()
		await _frames(2)
		t.eq("rung: a tier click under the pause menu changes nothing", game.run.selected_run_tier(), 0)
		await _send(_key(KEY_P))
		t.check("rung: pause closed again", not menu.is_open())
	game.flow._engage()
	await _frames(2)
	t.check("rung: engaging stage 1's Warden closes the tier and the card, the gift stays on its rack", not game.run.run_tier_open()
		and not card.showing() and not card.wants_pointer() and game.build.racks.gift_waits())
	t.check("rung: look comes back", game.captured and not game.get_meta("menu_held", false))
	yaw = game.camera.yaw
	await _send(_motion())
	t.check("rung: mouse motion turns the camera again", not is_equal_approx(game.camera.yaw, yaw))
	game.test_mode = true


func _summary() -> void:
	await _begin(false)
	var quits: int = game.quits
	game.flow._end_run(false)
	await _frames(3)
	t.eq("summary: a lost run ends on the summary", game.flow.state_name(), "summary")
	game.summary_latched = true
	await _send(_key(KEY_ESCAPE))
	t.eq("summary: Esc under the input latch stays on the summary", game.flow.state_name(), "summary")
	game.summary_latched = false
	await _send(_key(KEY_ESCAPE))
	t.eq("summary: Esc quits nothing", game.quits, quits)
	t.check("summary: Esc lands on the title with the camp open, as K does", game.flow.state_name() == "title" and game.screens.camp_open(), game.flow.state_name())
	# One key starts one thing: right after it the next press is swallowed.
	game.key_gate.step(KeyGate.SETTLE_S)
	await _send(_key(KEY_ESCAPE))
	t.check("summary: Esc leaves the camp for the title", game.flow.state_name() == "title" and not game.screens.camp_open())
	t.eq("summary: and still quits nothing", game.quits, quits)
	game.test_mode = true
