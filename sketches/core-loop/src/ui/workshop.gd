extends CanvasLayer

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const StationStrip := preload("res://src/ui/station_strip.gd")
const TreePick := preload("res://src/ui/tree_pick.gd")
const PickQuiet := preload("res://src/ui/pick_quiet.gd")
const MossBubble := preload("res://src/ui/moss_bubble.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const CompanionPanel := preload("res://src/ui/companion_panel.gd")
const Bindings := preload("res://src/core/bindings.gd")
const ACTIONS := {
	"carry": [KEY_V, JOY_BUTTON_LEFT_SHOULDER, "V", "L3 + LB"],
	"part": [KEY_4, JOY_BUTTON_DPAD_LEFT, "4", "L3 + Left"],
	"cell": [KEY_5, JOY_BUTTON_INVALID, "5", ""],
	"repair": [KEY_6, JOY_BUTTON_DPAD_RIGHT, "6", "L3 + Right"],
	"next": [KEY_T, JOY_BUTTON_DPAD_UP, "T", "L3 + Up"],
	"rig": [KEY_V, JOY_BUTTON_LEFT_SHOULDER, "V", "L3 + LB"],
	"fuel": [KEY_G, JOY_BUTTON_DPAD_DOWN, "G", "L3 + Down"],
	"reroll": [KEY_G, JOY_BUTTON_DPAD_DOWN, "G", "L3 + Down"],
}
const LAYER := 4
const STATION_KEY := "workshop:station"
const BRIEF_LINE := "Spillway Works. Running perfectly. Go and fix that."
const BRIEF_WORDS := "Take one of three."
const BRIEF_ROW_H := 44.0
const OUTSIDE_RUN := ["title", "class_select"]

var game
var station_prompt := StationStrip.new()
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
var _turn_put_off := false
var _next_park := false
var _rolled_off := false
var _stood := 0.0
var _offer_after_ride := false
var _kit_waits := false
# The vent offers itself once on a stage; after that only to a ball that comes to a stop by it.
const VENT_STOP_MPS := 6.0
const STOOD_S := 0.4
var _vent_visit := 0
# Up, or bumped by a bigger card, while the ball has not left the vent.
var _vent_here := false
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
	station_prompt.name = "StationPrompt"
	station_prompt.visible = false
	station_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(station_prompt)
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
		_offer_after_ride = false
		close_all())
	game.events.stage_entered.connect(func(_i: int, retry: bool):
		if _offer_after_ride:
			_offer_after_ride = false
			_offer_later()
		if retry:
			close_all()
			# A turn not taken yet comes back with the ball, or it would wait a whole world.
			_kit_waits = tree() != null and tree().turn_pending())
	game.events.flow_changed.connect(func(_s: String):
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


func tree():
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
	_next_park = t.pending() and not _card_due(t)
	if not _card_due(t):
		if pick.is_open():
			close_pick()
		else:
			_resync_start_card()
		return
	if _turn_put_off and t.turn_pending():
		return
	# Keep the kit choice, but don't pause the river between impact and the crest.
	if game.flow.riding_exit():
		_offer_after_ride = true
		return
	if pick.is_open() and pick.depth == t.next_depth():
		return
	open_pick()
	if not pick.is_open():
		_resync_start_card()


# In the park behind a fallen boss only the turn of the craft opens; an upgrade waits one park.
func _card_due(t) -> bool:
	if t == null or not t.pending():
		return false
	var world = game.get("world")
	return t.turn_pending() or world == null or not world.has_method("turn_park") or not world.turn_park()


func _resync_start_card() -> void:
	if game.flow != null and game.flow.in_play():
		game.flow.show_start_card()


func open_pick() -> void:
	var t = tree()
	if not _card_due(t):
		return
	var held: bool = not pick.is_open() and game.flow.in_play() \
			and (not game.flow.choice_may_open() if _kit_waits else game.flow.choice_blocked())
	if held:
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
	pick.open(t.class_id, depth, nodes, t.path(), color, kind)
	_resync_start_card()
	_apply_hold()


func _swap_late_offer() -> void:
	var t = tree()
	if pick.is_open() and t != null and t.skip():
		open_pick()


func close_pick(chosen_index := -1) -> void:
	pick.close(chosen_index)
	if game.flow != null and game.flow.in_play():
		game.flow.show_start_card()
	_apply_hold()


# "Later" on a turn of the craft means the next time the ball comes to rest. The rest the card was
# put off in does not count, and neither does a bump that stops the ball for a moment.
func put_off() -> void:
	var t = tree()
	_turn_put_off = t != null and t.turn_pending()
	_rolled_off = false
	_stood = 0.0
	close_pick()


func _step_put_off(delta: float) -> void:
	if not _turn_put_off or not game.flow.in_stage():
		return
	if not game.flow.slow():
		_rolled_off = true
		_stood = 0.0
	elif _rolled_off:
		_stood += delta
		if _stood >= STOOD_S:
			_turn_put_off = false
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
	if t.pending():
		open_pick()
	else:
		close_pick(index)


func close_all() -> void:
	_turn_put_off = false
	_next_park = false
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
	return pick.is_open() or ((_offer_pending or _kit_waits) and _card_due(t))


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
	if game.flow.in_play():
		if not at_station() or pick.is_open():
			return false
	if game.run.companion.is_empty():
		return false
	return companion_panel.open()


func _outside_run() -> bool:
	return game.flow.state_name() in OUTSIDE_RUN


func _audio():
	var presentation = game.presentation if game != null else null
	var audio = presentation.get("audio") if presentation != null else null
	return audio if audio != null and audio.has_method("play") else null


var _ws_accum := 0.0


func _process(_delta: float) -> void:
	_step_put_off(_delta)
	if _next_park and game.flow.in_stage() and _card_due(tree()):
		_next_park = false
		_kit_waits = true
	if _kit_waits and game.flow.in_stage() and game.flow.choice_may_open():
		_kit_waits = false
		_sync_pick()
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and not armed:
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
	_sync_station()


func at_station() -> bool:
	return game.flow.in_stage() and game.build != null and game.build.economy.station == "Salvage"


func _sync_station() -> void:
	if game.flow.in_play() and companion_panel.is_open() and not at_station():
		companion_panel.close()
	var terminal = game.build.economy
	var wanted: bool = armed and game.flow.in_stage() and not _held and not companion_panel.is_open() \
		and not get_tree().paused and (terminal.preview != "" or terminal.can_repair())
	# No station card opens over a Warden, a boss or a ride.
	wanted = wanted and not game.flow.choice_blocked()
	var visit := hash([game.flow.run_key(), game.run.stage])
	var vent: bool = terminal.preview == "" and terminal.can_repair()
	_vent_here = _vent_here and vent
	if wanted and vent and not _vent_here and _vent_visit == visit:
		wanted = game.player.planar_velocity().length() < VENT_STOP_MPS
	# A ball rushing past chooses nothing: a greeting that is still being read stays up. Slow down and
	# the forge takes the screen at once. A gate leads out of the stage, so its panel never waits.
	if wanted and terminal.preview == "Salvage" and bubble.greeting() and not station_prompt.visible:
		wanted = game.player.planar_velocity().length() < VENT_STOP_MPS
	# A forge or gate in reach is a choice on the screen: it is the one card while the ball is there.
	var busy = game.ctx.get("screen_busy")
	if busy != null:
		if wanted:
			wanted = busy.claim(STATION_KEY, ScreenBusy.Rank.STORY)
		else:
			busy.done(STATION_KEY)
	station_prompt.visible = wanted
	if wanted and vent:
		_vent_here = true
		_vent_visit = visit
	if station_prompt.visible:
		station_prompt.sync(terminal, ACTIONS, screen_size())
		station_prompt.ball = game.hud.ball_rect
		station_prompt.clear_of(game.hud.ball_rect(), screen_size())


func station_key(event: InputEvent) -> bool:
	if not game.flow.in_stage() or pick.is_open() or briefing() or companion_panel.is_open() or not event.is_pressed() or event.is_echo():
		return false
	var terminal = game.build.economy
	if _companion_wanted(event):
		if not open_companion():
			return false
		_consume_pad(event)
		return true
	if event is InputEventJoypadButton:
		if (terminal.preview == "" and not terminal.can_repair()) or not Input.is_joy_button_pressed(event.device, Bindings.CONSUMABLE_PAD):
			return false
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	if key == KEY_7:
		key = KEY_G
	for action in ACTIONS:
		if action in ["carry", "reroll"] and terminal.preview != "Draft":
			continue
		if action in ["rig", "fuel"] and terminal.preview != "Salvage":
			continue
		var binding: Array = ACTIONS[action]
		if key == binding[0] or (key == KEY_8 and action == "carry") or (event is InputEventJoypadButton and event.button_index == binding[1]):
			if event is InputEventJoypadButton:
				Bindings.claim_consumable_chord()
				_consume_pad(event)
			var accepted: bool
			if action == "part" and (terminal.station == "Salvage" or terminal.cell_selected):
				accepted = station_prompt.visible and terminal.commit(station_prompt.revision)
			else:
				accepted = terminal.take(action)
			if not accepted:
				return false
			_sync_station()
			var audio = _audio()
			if audio != null:
				audio.play("shop_rerolled" if action == "reroll" else "shop_bought", 0.0, 1.0, "UI")
			return true
	return false


func _consume_pad(event: InputEvent) -> void:
	if event is InputEventJoypadButton and game.player.source.has_method("consume_button"):
		game.player.source.consume_button(event.button_index)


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
	if station_key(event) or (not game.flow.in_play() and _companion_wanted(event) and open_companion()):
		get_viewport().set_input_as_handled()


func _companion_wanted(event: InputEvent) -> bool:
	var state: String = game.flow.state_name()
	var outside := _outside_run()
	if not (state == "dead" or state == "summary" or outside or at_station()):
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
		close_pick()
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
