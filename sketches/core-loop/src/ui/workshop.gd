extends CanvasLayer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const TreeAhead := preload("res://src/core/tree_ahead.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const PickQuiet := preload("res://src/ui/pick_quiet.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const CompanionPanel := preload("res://src/ui/companion_panel.gd")
const Bindings := preload("res://src/core/bindings.gd")
const LAYER := 4
const BRIEF_LINE := "Spillway Works. Running perfectly. Go and fix that."
const BRIEF_WORDS := "Take one of three."
const BRIEF_ROW_H := 44.0
const OUTSIDE_RUN := ["title", "class_select"]

var game
var armed := true
var _start_pointer_held := false
var pick
var brief: ColorRect
var _brief_line: Label
var bubble
var _bubble_hid := false
var _pick_quiet := false
var companion_panel
var _offer_pending := false
var _put_off := false
var _asked_ahead := false
var _rolled_off := false
var _stood := 0.0
var _kit_waits := false
const STOOD_S := 0.4
var _held := false
var _brief_hush: Array = []
var _paused := false


func _init() -> void:
	name = "Workshop"


func _ready() -> void:
	if game == null:
		setup(get_parent())


func setup(game_ref) -> void:
	game = game_ref
	armed = not game.test_mode
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	bubble = MossBubble.new()
	add_child(bubble)
	var lines := MomentWatch.new()
	add_child(lines)
	lines.setup(game, bubble)
	game.ctx.lines = lines
	if game.ctx.get("screen_busy") != null:
		game.ctx.screen_busy.add_source(pausing)
	brief = ColorRect.new()
	brief.color = Color("10191dde")
	brief.set_anchors_preset(Control.PRESET_FULL_RECT)
	brief.mouse_filter = Control.MOUSE_FILTER_STOP
	brief.visible = false
	add_child(brief)
	_brief_line = Label.new()
	_brief_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_brief_line.add_theme_font_override("font", UiFonts.bold())
	_brief_line.add_theme_font_size_override("font_size", UiTokens.LABEL)
	_brief_line.add_theme_color_override("font_color", Palette.LEDGER_CREAM)
	_brief_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brief.add_child(_brief_line)
	pick = TreePick.new()
	add_child(pick)
	pick.chosen.connect(choose)
	pick.later.connect(put_off)
	pick.swap_requested.connect(_swap_late_offer)
	# The tween can finish after this frame's workshop update. Release input
	# on the very frame the kit leaves, even at a slow render cadence.
	pick.visibility_changed.connect(func():
		if not pick.visible and brief.visible:
			_show_briefing(true))
	companion_panel = CompanionPanel.new()
	add_child(companion_panel)
	companion_panel.setup(game)
	companion_panel.closed.connect(func():
		if not game.flow.in_play():
			game.flow.persist_companion())
	game.events.tree_offered.connect(func(_c: String, _d: int, _choices: Array): _offer_later())
	game.events.tree_picked.connect(func(_c: String, _n: String, _d: int): _offer_later())
	game.events.run_started.connect(func(_c: String):
		close_all())
	game.events.stage_entered.connect(func(_i: int, retry: bool):
		if retry:
			close_all()
		# What is still owed comes along, put off or not.
		_put_off = false
		_kit_waits = armed and tree() != null and tree().pending())
	game.flow.before_ride = hold_ride
	game.events.flow_changed.connect(func(s: String):
		if s != "victory":
			_asked_ahead = false
		if not game.flow.in_play():
			close_all()
		else:
			companion_panel.close()
			if _held:
				game.sync_holds()
				game.capture_mouse(false)
		sync_start_card_pointer())


func _start_card_showing() -> bool:
	var card = game.flow.get("start_card") if game.flow != null else null
	return card != null and card.showing()


func _start_card_wants_pointer() -> bool:
	var card = game.flow.get("start_card") if game.flow != null else null
	return card != null and card.wants_pointer()


func sync_start_card_pointer() -> void:
	if _start_card_wants_pointer():
		if not _start_pointer_held:
			_start_pointer_held = true
			game.sync_holds()
		game.capture_mouse(false)
	elif _start_pointer_held:
		_start_pointer_held = false
		game.sync_holds()
		game.recapture_mouse()


func tree() -> Variant:
	return game.player.get("tree") if game.player != null else null


func screen_size() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600.0, 900.0)


func _offer_later() -> void:
	if _offer_pending:
		return
	_offer_pending = true
	_sync_pick.call_deferred()


func _sync_pick() -> void:
	_offer_pending = false
	var t = tree()
	if not armed or t == null or not game.flow.in_play():
		return
	_kit_waits = t.pending() and not _put_off
	if not _card_due(t):
		if pick.is_open():
			close_pick()
		else:
			_resync_start_card()
	elif pick.is_open() and pick.depth != t.next_depth():
		open_pick()


# The turn of the craft is chosen where the world was won: the win has told all it has to tell, and the ride to the next
# world has not begun. The page of the won world is read first; the ball rolls on meanwhile. True holds the ride back,
# until the card has gone from the screen. An upgrade that found no calm moment in the whole world comes here in its
# place, before the next world buries it; the turn then waits for the next park, as it does for whoever leaves early.
func hold_ride() -> bool:
	if pick.visible:
		return true
	var world = game.get("world")
	# Whoever leaves while the trophy is still up is owed the turn: it does not lie over the trophy.
	if game.flow.win_still_telling():
		return false
	if _asked_ahead or not armed or world == null or not world.has_method("offer_turn_ahead"):
		return false
	if not _upgrade_owed() and not _turn_ahead(world):
		return false
	if game.screens != null and not game.flow.win_left() and not game.screens.clear_won_page():
		return true
	# Nor does it come in the middle of a hard turn. Who turns on and on gets it in the next park.
	if game.flow.choice_wait.steered_hard():
		if not game.flow.ride_overdue():
			return true
		var _owed := _turn_ahead(world)
		return false
	_asked_ahead = true
	open_pick()
	return pick.is_open()


func _turn_ahead(world: Variant) -> bool:
	return world.offer_turn_ahead()


func _upgrade_owed() -> bool:
	var t: UpgradeTree = tree()
	return t != null and t.pending() and not t.turn_pending()


# In the park behind a fallen boss, and in one where a turn was taken, an upgrade waits one park.
func _card_due(t) -> bool:
	if t == null or not t.pending():
		return false
	var world = game.get("world")
	if world == null or not world.has_method("turn_park"):
		return true
	return not (world.turn_spent() if t.turn_pending() else world.turn_park())


func _resync_start_card() -> void:
	if game.flow != null and game.flow.in_play():
		game.flow.show_start_card()


func open_pick() -> void:
	var t = tree()
	if not _card_due(t):
		return
	if not pick.is_open() and game.flow.in_play() and game.flow.choice_blocked():
		_kit_waits = true
		return
	_kit_waits = false
	var depth: int = t.next_depth()
	var nodes: Array = t.offered(t.class_id, depth)
	var kind: String = t.offer_kind(depth)
	if nodes.size() != (2 if kind == UpgradeTree.OFFER_PAIR else 1):
		return
	var color: Color = game.run.class_def.color if game.run.class_def != null else Palette.SAND
	companion_panel.close()
	var fresh: bool = not pick.is_open()
	pick.open(t.class_id, depth, nodes, t.path(), color, kind, TreeAhead.pairs(t, nodes))
	var audio = _audio()
	if fresh and audio != null:
		audio.play("tree_offered")
	_resync_start_card()
	_apply_hold()


func _swap_late_offer() -> void:
	var t = tree()
	if pick.is_open() and t != null and t.skip():
		open_pick()


func close_pick(chosen_index := -1) -> void:
	pick.close(chosen_index)
	if game.flow != null:
		game.flow.choice_closed()
		if game.flow.in_play():
			game.flow.show_start_card()
	_apply_hold()


# "Later" means the next time the ball comes to rest, or the next park. The rest the card was
# put off in does not count, and neither does a bump that stops the ball for a moment.
func put_off() -> void:
	var t = tree()
	_put_off = t != null and t.pending()
	_kit_waits = false
	_rolled_off = false
	_stood = 0.0
	close_pick()


func _step_put_off(delta: float) -> void:
	if not _put_off or not game.flow.in_stage():
		return
	if not game.flow.slow():
		_rolled_off = true
		_stood = 0.0
	elif _rolled_off:
		_stood += delta
		if _stood >= STOOD_S:
			_put_off = false
			_kit_waits = true


func choose(index: int) -> void:
	var t = tree()
	if t == null or not pick.is_open():
		return
	var nodes: Array = t.offered(t.class_id, pick.depth)
	if index < 0 or index >= nodes.size():
		return
	if not t.pick(String(nodes[index]["id"])):
		return
	close_pick(index)


func close_all() -> void:
	_put_off = false
	_kit_waits = false
	if pick.is_open():
		pick.close()
	companion_panel.close()
	_apply_hold()


func held() -> bool:
	return _held


func pointer_held() -> bool:
	return _start_pointer_held


func card_holds_only() -> bool:
	return _start_pointer_held and not _held and not get_tree().paused


func pausing() -> bool:
	return _paused


func _apply_hold() -> void:
	var briefed := briefing()
	_hold_quiet(armed and _start_card_showing())
	var held_now: bool = pick.is_open() or briefed
	var pause: bool = pick.is_open() or briefed
	_show_briefing(briefed)
	if held_now == _held and pause == _paused:
		return
	_held = held_now
	_paused = pause
	game.sync_holds()
	if held_now:
		game.capture_mouse(false)
		return
	if _start_card_wants_pointer():
		sync_start_card_pointer()
		return
	game.recapture_mouse()


func _hold_quiet(on: bool) -> void:
	if on and _brief_hush.is_empty():
		_brief_hush = PickQuiet.hush(self)
	elif not on and not _brief_hush.is_empty():
		PickQuiet.restore(_brief_hush)
		_brief_hush = []


func _exit_tree() -> void:
	_hold_quiet(false)
	_held = false
	_paused = false
	_start_pointer_held = false
	if game != null and is_instance_valid(game) and game.is_inside_tree() and game.has_method("sync_holds"):
		game.sync_holds()


func quiet(on: bool) -> void:
	_pick_quiet = on
	_sync_bubble()


func _sync_bubble() -> void:
	if _pick_quiet or game.hud.holding_dialogue():
		if bubble.visible:
			bubble.visible = false
			_bubble_hid = true
	elif _bubble_hid:
		bubble.visible = true
		_bubble_hid = false


func briefing() -> bool:
	return armed and _start_card_showing() and not pick.is_open()


func kit_pick_due() -> bool:
	if not armed:
		return false
	var t = tree()
	return pick.is_open() or (_kit_waits and _card_due(t) and game.flow.choice_due())


func sync_briefing() -> void:
	_apply_hold()


func _show_briefing(on: bool) -> void:
	brief.visible = on
	if not on:
		return
	var card = game.flow.start_card
	card.hold_deal(pick.visible)
	_brief_line.visible = not pick.visible
	_brief_line.text = BRIEF_WORDS if game.flow.start_pick_at_yard() else BRIEF_LINE
	_brief_line.position = Vector2(0.0, card.position.y - BRIEF_ROW_H - 22.0)
	_brief_line.size = Vector2(screen_size().x, BRIEF_ROW_H)


func open_companion() -> bool:
	var screens = game.screens
	if screens != null and (screens.overlay_open() or screens.settings_open()):
		return false
	if game.summary_shut():
		return false
	if _outside_run() and game.ctx.profile != null:
		game.run.companion = game.flow.profile_companion()
	if game.flow.in_play() or game.run.companion.is_empty():
		return false
	return companion_panel.open()


func _outside_run() -> bool:
	return game.flow.state_name() in OUTSIDE_RUN


func _audio() -> Variant:
	var presentation = game.presentation if game != null else null
	var audio = presentation.get("audio") if presentation != null else null
	return audio if audio != null and audio.has_method("play") else null


var _ws_accum := 0.0


func _process(_delta: float) -> void:
	_step_put_off(_delta)
	if _kit_waits and armed and not pick.is_open() and _card_due(tree()) and game.flow.choice_due():
		open_pick()
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("crowd_paced", false)) and not armed:
		_ws_accum += _delta
		if _ws_accum < 0.08:
			return
		_ws_accum = 0.0
	else:
		_ws_accum = 0.0
	sync_start_card_pointer()
	_apply_hold()
	_sync_bubble()
	if _held and game.mouse_captured():
		game.capture_mouse(false)
	if game.flow.in_play() and companion_panel.is_open():
		companion_panel.close()


func _input(event: InputEvent) -> void:
	if game != null:
		if game.notes_held():
			return
		var menu = game.get_node_or_null("PauseMenu")
		if menu != null and menu.is_open():
			return
	if briefing():
		if _notes_key(event):
			get_viewport().set_input_as_handled()
		return
	if not armed:
		return
	if companion_panel.is_open():
		if companion_panel.handle(event):
			get_viewport().set_input_as_handled()
		return
	if pick.is_open():
		if _pick_key(event):
			get_viewport().set_input_as_handled()
		return
	if not game.flow.in_play() and _companion_wanted(event) and open_companion():
		get_viewport().set_input_as_handled()


func _companion_wanted(event: InputEvent) -> bool:
	var state: String = game.flow.state_name()
	var outside := _outside_run()
	if not (state == "dead" or state == "summary" or outside):
		return false
	if not outside and game.run.companion.is_empty():
		return false
	if event is InputEventKey:
		return event.pressed and not event.echo and event.physical_keycode == KEY_M
	return event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_LEFT_SHOULDER \
		and not Input.is_joy_button_pressed(event.device, Bindings.CONSUMABLE_PAD)


func _note_menu_nav() -> void:
	var audio = _audio()
	if audio != null and audio.has_method("note_menu_nav"):
		audio.note_menu_nav()


func _pick_key(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_KP_1:
				pick.chosen.emit(0)
				return true
			KEY_2, KEY_KP_2:
				if tree().offer_kind(pick.depth) == UpgradeTree.OFFER_TAKE_OR_SKIP:
					_swap_late_offer()
				else:
					pick.chosen.emit(1)
				return true
			KEY_A:
				_note_menu_nav()
				pick.step_focus(-1)
				return true
			KEY_D:
				_note_menu_nav()
				pick.step_focus(1)
				return true
			KEY_P:
				return true
	if _notes_key(event):
		if event.is_pressed() and not event.is_echo():
			pick.read_parts()
		return true
	if event.is_action_pressed("ui_cancel"):
		put_off()
		return true
	if event.is_action_pressed("ui_left"):
		pick.step_focus(-1)
		return true
	if event.is_action_pressed("ui_right"):
		pick.step_focus(1)
		return true
	if event.is_action_pressed("ui_accept"):
		if event is InputEventJoypadButton:
			pick.confirm_pad()
		else:
			pick.confirm()
		return true
	return false


func _notes_key(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.physical_keycode == KEY_TAB
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK
