extends CanvasLayer

# From the last hit to rolling again. The picture of the hit holds, a card says it is the next morning, and
# the new run is behind it. Any key goes on. One key, or a click on it, opens the full page with the numbers
# instead, and the same closes it again: the morning goes on from its card.
# What the card said stays readable on a slip at the edge of the new run, and the field notes keep it.
# Left alone it goes on by itself, but only while somebody plays. It stands still while the window has no focus,
# and after a run in which nobody touched the controls the card waits for a key.

const MorningCard := preload("res://src/ui/morning_card.gd")
const MorningSlip := preload("res://src/ui/morning_slip.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ToolMeaning := preload("res://src/ui/instruments/tool_meaning.gd")
const LastHit := preload("res://src/ui/last_hit.gd")
const FoeShapes := preload("res://src/ui/foe_shapes.gd")
const Trail := preload("res://src/core/trail.gd")
const LastDay := preload("res://src/core/last_day.gd")
const KeyGate := preload("res://src/ui/key_gate.gd")
const MossMornings := preload("res://src/core/moss_mornings.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const AbilityState := preload("res://src/core/ability_state.gd")

enum { OFF, HELD, CARD, LIFT, PAGE }

const LAYER := 118
# A key hammered in the last fight is not an answer to the picture.
const DEAF_S := 0.35
const HOLD_S := 2.0
const COVER_S := 0.18
const CARD_S := 2.0
# The card has been punched and stands still when the new run is built behind it.
const BUILD_AT_S := MorningCard.UP_S
const LIFT_S := 0.28
# A park that never reports ready must not keep the player on the card.
const READY_MAX_S := 12.0
const FRAME_MAX_S := 0.4
# While the picture stands the screen draws only what carries this bit. Signs, notices and flashes of the last
# fight sit on many layers, and all of them stand still with the world.
const PICTURE_BIT := 1 << 19
const ALL_LAYERS := 0xFFFFFFFF
const STAMP_CUE := "fight_arm_stamp"
const STICK_MIN := 0.2

var game
var enabled := false
var phase := OFF
var card: MorningCard
var hit: LastHit
var slip: MorningSlip
var page_key: Control
var _t := 0.0
var _pressed := false
var _rolling := false
var _launch := Vector3.ZERO
var _hud_was := true
var _seen := 0
var _deaf := 0.0
var _away := false
# Somebody touched the controls in this run.
var _played := false
var _run := ""
# The pilots who were free when this run began.
var _free: Array[String] = []
var _waits := false
var _ledger := {}
var _unread := false


func setup(game_ref) -> void:
	name = "NextMorning"
	game = game_ref
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	hit = LastHit.new()
	add_child(hit)
	hit.setup(game)
	game.flow.foe_of = FoeShapes.id_of
	card = MorningCard.new()
	add_child(card)
	card.punched.connect(_stamp)
	slip = MorningSlip.new()
	game.add_child(slip)
	page_key = Control.new()
	page_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_key.draw.connect(func():
		page_key.draw_set_transform_matrix(MorningCard.frame(page_key.size))
		MorningCard.draw_page_key(page_key, "Back"))
	add_child(page_key)
	page_key.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item: CanvasItem in [hit, card]:
		item.visibility_layer |= PICTURE_BIT
		for part: CanvasItem in item.find_children("*", "CanvasItem", true, false):
			part.visibility_layer |= PICTURE_BIT
	_close()
	game.events.flow_changed.connect(_on_flow_changed)
	# A slip belongs to the run it opened in. A run that starts here opens its own once the card lifts.
	game.events.run_started.connect(func(_class_id: String): slip.close())


# True for an end of a run that this module tells. The page stays hidden then.
func tells(state: String) -> bool:
	return enabled and state == "summary" and not game.flow.run_won and not game.bot_driven


func busy() -> bool:
	return phase not in [OFF, PAGE]


# The picture or the card is in front, so whatever plays behind it is not played by anybody yet.
func covers() -> bool:
	return phase == HELD or phase == CARD


# The world stands still while the picture of the hit holds, and until the card hides it.
func holding() -> bool:
	return phase == HELD or (phase == CARD and not _rolling)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _away:
		_back()


# What stood there is new to whoever comes back, so its time begins again. The click that gave the window its
# focus is not an answer to it.
func _back() -> void:
	_away = false
	_deaf = DEAF_S
	_pressed = false
	if covers():
		_t = minf(_t, COVER_S) if phase == CARD else 0.0


func _on_flow_changed(state: String) -> void:
	if game.run != null and game.run.run_id != _run:
		_run = game.run.run_id
		_played = false
		_free = _free_pilots()
	# The run behind the card can end before the card is gone. That is a death like any other.
	if tells(state) and (phase in [OFF, LIFT] or (phase == CARD and _rolling)):
		_close()
		_begin()
	elif phase != OFF and state != "summary" and (phase == PAGE or not _rolling):
		_close()
		game.sync_holds()


func _free_pilots() -> Array[String]:
	var out: Array[String] = []
	var profile = game.ctx.profile
	for def in ClassDef.all():
		if not def.starter and profile != null and profile.has_pilot(def.id):
			out.append(def.id)
	return out


# What the last death left to say: its `line`, the `cogs` and `parts` that went with the run and the pictures of the
# `tools` that stayed. After a launch only the line is known. Empty when nothing ever ended a run.
func last_words() -> Dictionary:
	var row := LastDay.last_hit(game.ctx.profile)
	if row.is_empty():
		return {}
	var said := _ledger.duplicate()
	said["line"] = MossMornings.line(row)
	if Trail.on():
		said["trail"] = Trail.marks(game.ctx.profile)
	return said


# The field notes open on it until it has been read there once.
func unread() -> bool:
	return _unread


func note_read() -> void:
	_unread = false
	slip.close()


# The old run is still there, with all it had.
func _take_stock() -> void:
	var tools := []
	var moves_by := ClassKit.slot_verb(AbilityState.MOVEMENT, game.run.class_def)
	for entry in AbilitySlots.new().slots(game) + [AbilitySlots.ultimate_slot(game)]:
		# What a rack lent goes with the run.
		if not entry.has("gear_mark"):
			tools.append(ToolMeaning.sign_for(entry, moves_by))
	_ledger = {"cogs": game.run.cogs, "parts": game.run.parts.size() + game.run.panels.size(), "tools": tools}
	_unread = true


func _begin() -> void:
	visible = true
	slip.close()
	_take_stock()
	_enter(HELD)
	_rolling = false
	_deaf = DEAF_S
	_waits = not _played
	_hud_was = game.hud.visible
	_only_picture(true)
	hit.show_hit(LastDay.last_hit(game.ctx.profile), game.combat.last_player_hit)
	game.sync_holds()
	_take_mouse.call_deferred()
	game.ctx.terrain.prepare_new_run()


# By then a key may have opened the page, which needs the pointer.
func _take_mouse() -> void:
	if phase == HELD:
		game.capture_mouse(true)


func _only_picture(on: bool) -> void:
	game.hud.visible = _hud_was and not on
	get_viewport().canvas_cull_mask = PICTURE_BIT if on else ALL_LAYERS


func _exit_tree() -> void:
	if holding():
		get_viewport().canvas_cull_mask = ALL_LAYERS


func _enter(next: int) -> void:
	phase = next
	_t = 0.0
	_pressed = false
	hit.visible = next == HELD or next == CARD
	card.visible = next == CARD or next == LIFT
	page_key.visible = next == PAGE
	KeyGate.hear_first(self)


func _close() -> void:
	if holding():
		_only_picture(false)
	phase = OFF
	visible = false
	hit.clear()
	card.visible = false
	page_key.visible = false


# The parks and the run are built in long frames, and the engine counts each as eight physics ticks at most. So
# all this goes by the clock on the wall. Before the run is there one frame counts for FRAME_MAX_S at most, or a
# long one would swallow the picture.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var passed := (now - _seen) / 1000000.0
	_seen = now
	step_slip(minf(passed, FRAME_MAX_S))
	if phase != OFF:
		step(passed if phase == CARD and _rolling else minf(passed, FRAME_MAX_S))


func step_slip(delta: float) -> void:
	if slip.left > 0.0:
		slip.step(delta, game.flow.in_play() and game.hud.visible and not get_tree().paused)


func step(delta: float) -> void:
	_deaf = maxf(0.0, _deaf - delta)
	if _away and covers():
		return
	_t += delta
	if busy():
		KeyGate.hear_first(self)
	match phase:
		HELD:
			hit.step(delta)
			if _t >= HOLD_S or _pressed:
				_open_card()
		CARD:
			card.modulate.a = minf(1.0, _t / COVER_S)
			card.step(delta)
			if not _rolling:
				if _t >= COVER_S and (_pressed or (_t >= BUILD_AT_S and not _waits and not card.page_lit)) and (not game.ctx.terrain.under_way(1) or _t >= READY_MAX_S):
					_start_run()
			elif (_t >= CARD_S or _pressed) and (game.first_park_drawn() or _t >= READY_MAX_S):
				_roll()
		LIFT:
			card.modulate.a = 1.0 - minf(1.0, _t / LIFT_S)
			if _t >= LIFT_S:
				_close()


func _open_card(again := false) -> void:
	_enter(CARD)
	card.modulate.a = 0.0
	var profile = game.ctx.profile
	card.open(LastDay.mornings(profile), MossMornings.line(LastDay.last_hit(profile)), game.reduced_motion_on(), again)
	card.show_freed(_free_pilots().filter(func(id: String) -> bool: return not id in _free))
	card.show_ledger(last_words())
	card.wait_for_key(_waits)
	game.capture_mouse(false)


# The ball waits at the gate while the card still covers it.
func _start_run() -> void:
	_rolling = true
	_only_picture(false)
	hit.clear()
	card.offer_page(false)
	card.wait_for_key(false)
	game.capture_mouse(true)
	game.flow.new_run()
	_launch = game.player.state.velocity
	game.player.set_frozen(true)
	game.sync_holds()


func _roll() -> void:
	_enter(LIFT)
	_played = false
	slip.open(last_words())
	if game.flow.in_play():
		game.player.set_frozen(false)
		game.player.reset_to(game.player.shown_position(), _launch)


func open_page() -> void:
	if not busy() or _rolling:
		return
	_close()
	visible = true
	_enter(PAGE)
	game.sync_holds()
	game.capture_mouse(false)
	game.arm_summary_latch()
	game.screens.show_end_page()


func close_page() -> void:
	game.screens.hide_end_page()
	_only_picture(true)
	_open_card(true)
	game.sync_holds()


func _stamp() -> void:
	var audio = game.audio()
	if audio != null:
		audio.play("menu_confirm", 0.0, 1.0, "UI", STAMP_CUE)


# A key can only reach a window that has the focus.
func _hear(event: InputEvent) -> void:
	if event is InputEventKey and _away:
		_back()
	if event is InputEventMouseMotion or event.is_pressed() or (event is InputEventJoypadMotion and absf(event.axis_value) > STICK_MIN):
		_played = true


func _input(event: InputEvent) -> void:
	_hear(event)
	if phase == OFF or phase == LIFT:
		return
	if phase == PAGE:
		if _wants_page(event) and event.pressed and not event.is_echo() and not game.summary_shut() and not game.key_gate.holding() \
				and not game.workshop().companion_panel.is_open():
			get_viewport().set_input_as_handled()
			close_page()
		return
	if event is InputEventMouseMotion:
		card.light_page(_on_page_key(event))
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.is_echo():
		return
	press(event)


func press(event: InputEvent) -> void:
	if _away or (_deaf > 0.0 and not event is InputEventKey):
		return
	if _wants_page(event):
		_waits = false
		open_page()
	elif _deaf <= 0.0:
		_waits = false
		_pressed = true


func _on_page_key(event: InputEventMouse) -> bool:
	if phase == PAGE:
		return MorningCard.on_page_key(event.position, page_key.size, "Back")
	return phase == CARD and card.page_offered and MorningCard.on_page_key(event.position, card.size, "Page")


func _wants_page(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.physical_keycode == KEY_TAB
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT and _on_page_key(event)
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK
