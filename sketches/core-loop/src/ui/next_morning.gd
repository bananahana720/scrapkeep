extends CanvasLayer

# From the last hit to rolling again. The picture of the hit holds, a card says it is the next morning, and
# the new run is behind it. Any key goes on. One key opens the full page with the numbers instead, and the
# same key closes it again: the morning goes on from its card.

const MorningCard := preload("res://src/ui/morning_card.gd")
const LastHit := preload("res://src/ui/last_hit.gd")
const LastDay := preload("res://src/core/last_day.gd")
const KeyGate := preload("res://src/ui/key_gate.gd")
const MossMornings := preload("res://src/core/moss_mornings.gd")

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
# While the picture stands the screen draws only what carries this bit. Signs, notices and flashes of the last
# fight sit on many layers, and all of them stand still with the world.
const PICTURE_BIT := 1 << 19
const ALL_LAYERS := 0xFFFFFFFF
const STAMP_CUE := "fight_arm_stamp"

var game
var enabled := false
var phase := OFF
var card: MorningCard
var hit: LastHit
var page_key: Control
var _t := 0.0
var _pressed := false
var _rolling := false
var _launch := Vector3.ZERO
var _hud_was := true
var _seen := 0


func setup(game_ref) -> void:
	name = "NextMorning"
	game = game_ref
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	hit = LastHit.new()
	add_child(hit)
	hit.setup(game)
	card = MorningCard.new()
	add_child(card)
	card.punched.connect(_stamp)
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


# True for an end of a run that this module tells. The page stays hidden then.
func tells(state: String) -> bool:
	return enabled and state == "summary" and not game.flow.run_won and not game.bot_driven


func busy() -> bool:
	return phase not in [OFF, PAGE]


# The world stands still while the picture of the hit holds, and until the card hides it.
func holding() -> bool:
	return phase == HELD or (phase == CARD and not _rolling)


func _on_flow_changed(state: String) -> void:
	if tells(state) and phase == OFF:
		_begin()
	elif phase != OFF and state != "summary" and (phase == PAGE or not _rolling):
		_close()
		game.sync_holds()


func _begin() -> void:
	visible = true
	_enter(HELD)
	_rolling = false
	_hud_was = game.hud.visible
	_only_picture(true)
	hit.show_hit(LastDay.last_hit(game.ctx.profile), game.combat.last_player_hit)
	game.sync_holds()
	game.capture_mouse.call_deferred(true)
	game.ctx.terrain.prepare_new_run()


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


# The run is built in one long frame, and the engine counts that as eight physics ticks at most. So the rest of
# the card goes by the clock on the wall.
func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var passed := (now - _seen) / 1000000.0
	_seen = now
	if phase != OFF:
		step(passed if phase == CARD and _rolling else delta / maxf(Engine.time_scale, 0.01))


func step(delta: float) -> void:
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
				if _t >= COVER_S and (_pressed or _t >= BUILD_AT_S) and (not game.ctx.terrain.under_way(1) or _t >= READY_MAX_S):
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


# The ball waits at the gate while the card still covers it.
func _start_run() -> void:
	_rolling = true
	_only_picture(false)
	hit.clear()
	card.offer_page(false)
	game.flow.new_run()
	_launch = game.player.state.velocity
	game.player.set_frozen(true)
	game.sync_holds()


func _roll() -> void:
	_enter(LIFT)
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
	game.capture_mouse(true)


func _stamp() -> void:
	var audio = game.audio()
	if audio != null:
		audio.play("menu_confirm", 0.0, 1.0, "UI", STAMP_CUE)


func _input(event: InputEvent) -> void:
	if phase == OFF or phase == LIFT:
		return
	if phase == PAGE:
		if _wants_page(event) and event.pressed and not event.is_echo() and not game.summary_shut() and not game.key_gate.holding() \
				and not game.workshop().companion_panel.is_open():
			get_viewport().set_input_as_handled()
			close_page()
		return
	if event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.is_echo():
		return
	press(event)


func press(event: InputEvent) -> void:
	if _wants_page(event):
		open_page()
	elif phase != HELD or _t >= DEAF_S:
		_pressed = true


func _wants_page(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.physical_keycode == KEY_TAB
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK
