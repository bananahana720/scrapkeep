extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Push := preload("res://tests/workshop/push.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const Parts := preload("res://src/build/parts.gd")
const Panels := preload("res://src/build/panels.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

var _t := T.new("ui_workshop_late_test")
var _game
var _workshop


func _initialize() -> void:
	_run()


func _run() -> void:
	root.gui_embed_subwindows = true
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.bot_driven = false
	_game.player.source = Intent.Scripted.new()
	_workshop = _game.get_node("Workshop")
	_workshop.armed = false
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await process_frame
	_game.flow.take_start_pick(0)
	_game.run.parts.assign(Parts.all_rows().keys().slice(0, 40))
	_game.build.recompute()
	var saved := UiTokens.reduced_motion
	for input in ["mouse", "keyboard", "pad"]:
		UiTokens.reduced_motion = input == "keyboard"
		await _late_offer(input)
	UiTokens.reduced_motion = saved
	await _pause_book()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _late_offer(input: String) -> void:
	var tree: UpgradeTree = _game.player.tree
	tree.world_one = false
	tree.max_depth = UpgradeTree.DEPTHS
	tree.late_offer = true
	tree.reset(tree.class_id)
	for depth in range(1, UpgradeTree.DEPTHS):
		tree.open_checkpoint()
		var offered := tree.offered(tree.class_id, depth)
		if offered.is_empty() or not tree.pick(offered[0].id):
			_t.check(input + " could not reach last checkpoint", false)
			return
	tree.open_checkpoint()
	_workshop.armed = true
	_workshop.open_pick()
	var pick = _workshop.pick
	for tick in 90:
		if not pick.prize().opening():
			break
		await process_frame
	await process_frame
	await process_frame
	var cards: Array = pick.cards()
	if not _t.check(input + " gets one live card", pick.is_open() and cards.size() == 1 and cards[0].skip_prompt_visible()):
		return
	var original: String = cards[0].node_id()
	var swap: Button = cards[0].swap_button()
	var card_rect: Rect2 = cards[0].get_global_rect()
	_t.check(input + " card is illustrated and the swap button hangs beside it", cards[0].emblem().has("picture")
		and not card_rect.intersects(swap.get_global_rect()) and root.get_visible_rect().encloses(swap.get_global_rect()),
		"%s beside %s" % [swap.get_global_rect(), card_rect])
	await _inspect_parts(input, original)
	match input:
		"mouse":
			Push.click(root, swap)
		"keyboard":
			Push.key(root, KEY_2)
		"pad":
			Push.pad(root, JOY_BUTTON_DPAD_RIGHT)
			Push.pad(root, JOY_BUTTON_A)
	cards = pick.cards()
	if not _t.check(input + " only swaps once", tree.late_skipped() and tree.pending() and pick.is_open()
			and cards.size() == 1 and not cards[0].skip_prompt_visible() and cards[0].node_id() != original):
		return
	var replacement: String = cards[0].node_id()
	_t.check(input + " sibling gets its own picture", cards[0].emblem().has("picture") and not KitArt.for_node(replacement).is_empty())
	Push.key(root, KEY_2)
	_t.check(input + " cannot reopen the skipped offer", tree.pending() and pick.cards()[0].node_id() == replacement)
	Push.key(root, KEY_1)
	_t.check(input + " takes the replacement immediately", not pick.is_open() and not tree.pending() and tree.path().back() == replacement)
	for tick in 150:
		if not pick.visible:
			break
		await process_frame
	_workshop.armed = false


func _inspect_parts(input: String, original: String) -> void:
	var pick = _workshop.pick
	var book = pick.parts_button()
	match input:
		"mouse":
			Push.click(root, book)
		"keyboard":
			Push.key(root, KEY_TAB)
		"pad":
			Push.pad(root, JOY_BUTTON_BACK)
	for tick in 5:
		await process_frame
	if not _t.check(input + " opens the fitted parts over the offer", book.popup_visible()
			and book.snapshot().parts.size() == 40 and not _game.notes_held()):
		return
	var popup: Window = book.find_children("*", "PopupPanel", true, false)[0]
	var list: ScrollContainer = popup.find_children("*", "ScrollContainer", true, false)[0]
	var center := Vector2(popup.position) + Vector2(popup.size) * 0.5
	_t.check(input + " the parts sheet stays centred", center.distance_to(root.get_visible_rect().get_center()) <= 1.0,
		"%s vs %s" % [center, root.get_visible_rect()])
	var up: Button = popup.find_child("PageUp", true, false)
	var down: Button = popup.find_child("PageDown", true, false)
	_t.check(input + " can see which way to page", down.is_visible_in_tree() and up.disabled and not down.disabled)
	_window_press(KEY_1)
	_t.check(input + " reading never takes the underlying card", book.popup_visible() and pick.is_open())
	if input == "pad":
		_window_press(KEY_NONE, JOY_BUTTON_RIGHT_SHOULDER)
	elif input == "mouse":
		_window_click(popup, down)
	else:
		_window_press(KEY_PAGEDOWN)
	_t.check(input + " can read beyond the first page", list.scroll_vertical > 0 and not up.disabled, "window %s, page %s of %d" %
		[popup.size, list.size, list.get_v_scroll_bar().max_value])
	match input:
		"mouse":
			_window_click(popup, popup.find_child("Back", true, false))
		"keyboard":
			_window_press(KEY_TAB)
		"pad":
			_window_press(KEY_NONE, JOY_BUTTON_B)
	await process_frame
	_t.check(input + " leaves the same offer pending", not book.popup_visible() and pick.is_open()
		and pick.cards()[0].node_id() == original and _game.player.tree.pending(),
		"popup %s offer %s pending %s" % [book.popup_visible(), pick.is_open(), _game.player.tree.pending()])


func _window_click(popup: Window, button: Button) -> void:
	var point := popup.get_screen_transform() * button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.pressed = pressed
		click.position = point
		click.global_position = point
		Input.parse_input_event(click)
		Input.flush_buffered_events()


# Feed the embedded window through the same dispatch path as a physical key.
func _window_press(key: Key, pad := -1) -> void:
	for pressed in [true, false]:
		var event
		if pad >= 0:
			event = InputEventJoypadButton.new()
			event.button_index = pad
		else:
			event = InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _pause_book() -> void:
	var menu = _game.get_node("PauseMenu")
	_game.run.panels.assign(Panels.ROWS.keys())
	_game.build.recompute()
	menu.open()
	for tick in 6:
		await process_frame
	var list: ScrollContainer = menu.build_read.find_children("*", "ScrollContainer", true, false)[0]
	var first: String = menu.focused_id()
	Push.key(root, KEY_PAGEDOWN)
	var paged := list.scroll_vertical > 0
	Push.pad(root, JOY_BUTTON_LEFT_SHOULDER)
	_t.check("pause pages the hull while menu focus stays put", menu.is_open() and paged
		and list.scroll_vertical == 0 and menu.focused_id() == first, "menu %s page %s top %d focus %s vs %s" %
		[menu.is_open(), paged, list.scroll_vertical, first, menu.focused_id()])
	Push.key(root, KEY_P)
