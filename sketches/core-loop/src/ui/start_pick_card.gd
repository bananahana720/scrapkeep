extends Control

signal pick_requested(index: int)
signal reroll_requested
signal tier_requested(tier: int)

const RunTier := preload("res://src/core/run_tier.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const WhyCallout := preload("res://src/ui/why_callout.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const Icons := preload("res://src/ui/icons.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Palette := preload("res://src/core/palette.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const PageShell := preload("res://src/ui/page_shell.gd")
const ChoiceButton := preload("res://src/ui/choice_button.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const PartCard := preload("res://src/ui/part_card.gd")


const ICON := 40.0
const KEY := 26.0
const FONT := UiTokens.LABEL
const EFFECT_FONT := UiTokens.CAPTION
const NAME_RISE := 10.0
const EFFECT_DROP := 15.0
const GAP := 10.0
const TILE_GAP := 14.0
const PAD := 15.0
const PIP := 5.0
const KEYS := ["key_1", "key_2", "key_3"]
const REROLL_KEY := "key_v"
const BRIEFING_SCALE := 1.4
const DEAL_TIME := 0.26
const STAGGER := 0.055
const UNLOCK_WORDS := "A win opens harder runs"
const TIER_WORD := "How hard?"
const RUNG := 34.0
const RUNG_GAP := 10.0
const RUNG_FONT := UiTokens.BODY
const LADDER_ROW := 26.0
const METER_ROW := 80.0
const METER_FONT := UiTokens.BODY
const METER_BAR := Vector2(110.0, 12.0)
const METER_GAP := 24.0
const CONTRACT_ROW := 112.0
const CONTRACT_STEP := 23.0
const CONTRACT_FONT := UiTokens.CAPTION
const CONTROLS_H := 120.0
const LADDER_H := 168.0
# The page that asks for nothing but the rung: the way on, and the keys at both ends of the row.
const GO_ROW := 184.0
const GO_SIZE := Vector2(190.0, 44.0)
const SIDE_KEYS := [["key_a", "pad_dl"], ["key_d", "pad_dr"]]
const CONTROLS_W := 780.0
const LADDER_W := 840.0
const REROLL_SIZE := Vector2(138.0, 38.0)

var _tiles: Array = []
var _tile_rects: Array[Rect2] = []
var _rerolls := 0
var _color := Palette.SAND
var _interactive := false
var _briefing := false
var _profile
var _run
var _tier_buttons := {}
var _looked := -1
var covered := Callable()
var reroll_button: Button
var go_button: ChoiceButton
var _tile_buttons: Array[Button] = []
var _frames: Array = []
var _drawn := {"frames": [], "gauges": []}
var _tile_plates := {}
var _faces: Array[Dictionary] = []
var _deal := 0.0
var _glint := 0.0
var _pad := false
var _under_kit := false
var _only_shift := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process_input(false)
	set_process_unhandled_input(false)
	add_to_group("flourish_avoid")


func _ready() -> void:
	set_process(visible and _briefing)
	set_process_input(_interactive)
	set_process_unhandled_input(false)


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	set_process_input(enabled)


func set_briefing(on: bool) -> void:
	_briefing = on


func _k() -> float:
	return BRIEFING_SCALE if _briefing else 1.0


func fight_live(flow) -> bool:
	return WhyCallout.warden_fight_live(flow)


func show_picks(run, profile = null, only_shift := false) -> void:
	_only_shift = only_shift
	_run = run
	_profile = profile
	var previous := _tiles
	_tiles = []
	_faces.clear()
	var pilot: String = run.class_id()
	if run.start_pick_pending() and not only_shift:
		var options: Array = run.start_pick_options()
		for i in mini(options.size(), KEYS.size()):
			var row := StartPicks.row(pilot, String(options[i]))
			if row.is_empty():
				continue
			_tiles.append({"key": KEYS[i], "icon": row["icon"], "name": row["name"], "id": row["id"], "effect": String(row.get("effect", ""))})
			if _briefing:
				_faces.append(PartCard.face(row))
	_rerolls = int(run.start_pick.get("rerolls_left", 0))
	if run.class_def != null:
		_color = ClassDef.screen_color(run.class_def.color)
	if not visible or _tiles != previous:
		_deal = 0.0
		_glint = 0.0
	visible = _tiles.size() == StartPicks.OFFERED or only_shift
	_pad = Glyphs.is_pad()
	set_process(visible and _briefing)
	custom_minimum_size = extent()
	size = extent()
	_layout_tiles()
	_frames = range(_tiles.size()).map(func(i):
		var box = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, i + 1)
		box.bg_color = Color(box.bg_color, 0.0)
		box.fade = 0.0
		return box)
	_controls()
	queue_redraw()


func hide_card() -> void:
	hold_deal(false)
	visible = false
	set_process(false)


# The briefing owns the pause and pointer immediately. Its controls become
# targets only when the departing kit is clear of the table.
func hold_deal(held: bool) -> void:
	if _under_kit == held:
		return
	_under_kit = held
	_deal = 0.0
	modulate.a = 0.0 if held else 1.0
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if held else Control.MOUSE_BEHAVIOR_INHERITED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if held else Control.FOCUS_BEHAVIOR_INHERITED
	queue_redraw()


func showing() -> bool:
	return visible


func wants_pointer() -> bool:
	return _interactive and visible and _run != null and _run.run_tier_open() and offered_tiers().size() > 1


func tiles() -> Array:
	return _tiles.duplicate(true)


func tile_rects() -> Array[Rect2]:
	return _tile_rects.duplicate()


func _tile_height() -> float:
	return PartCard.SIZE.y if _briefing else ICON + PAD * 2.0


func _layout_tiles() -> void:
	var widths := []
	var total := TILE_GAP * _k() * maxf(0.0, _tiles.size() - 1)
	for tile in _tiles:
		var width := _tile_width(tile)
		widths.append(width)
		total += width
	_tile_rects.clear()
	var x := (size.x - total) * 0.5
	for width in widths:
		_tile_rects.append(Rect2(x, 0.0, width, _tile_height()))
		x += width + TILE_GAP * _k()


func rerolls_left() -> int:
	return _rerolls


func _tile_width(tile: Dictionary) -> float:
	if _briefing:
		return PartCard.SIZE.x
	var k := _k()
	var words := maxf(UiDraw.width(String(tile["name"]), int(FONT * k)), UiDraw.width(String(tile.get("effect", "")), int(EFFECT_FONT * k)))
	return (PAD + KEY + GAP + ICON + GAP + PAD) * k + words


func extent() -> Vector2:
	var w := 0.0
	for tile in _tiles:
		w += _tile_width(tile)
	w += TILE_GAP * _k() * maxf(0.0, _tiles.size() - 1)
	if not _interactive:
		return Vector2(w, _controls_top())
	var extra_h := 28.0 if not _active_override_names().is_empty() else 0.0
	if ladder_shown():
		return Vector2(maxf(w, LADDER_W), _controls_top() + (GO_ROW + GO_SIZE.y if _only_shift else LADDER_H) + extra_h)
	return Vector2(maxf(w, CONTROLS_W), _controls_top() + CONTROLS_H + extra_h)


func _run_world() -> int:
	if _run != null and "world" in _run:
		return maxi(1, int(_run.world))
	return 1


func _active_override_names() -> PackedStringArray:
	var out := PackedStringArray()
	if _profile == null or not _profile.has_method("camp"):
		return out
	for cid in MetaOptions.active_overrides(_profile):
		out.append(String(MetaOptions.override_row(cid).get("name", cid)))
	return out


func _controls_top() -> float:
	if _only_shift:
		return 0.0
	return _tile_height() + PIP * 3.0 * _k()


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if visible:
		for i in _tiles.size():
			var tile: Dictionary = _tiles[i]
			out.append(String(tile["name"]))
			if _briefing:
				out.append_array(PackedStringArray(_faces[i].effect))
				if not _faces[i].extra.is_empty():
					out.append(_faces[i].extra)
			elif String(tile.get("effect", "")) != "":
				out.append(String(tile["effect"]))
		if _interactive and not ladder_open():
			out.append(UNLOCK_WORDS)
		elif _interactive and not _run.run_tier_open():
			out.append(_held_words())
		elif _interactive:
			out.append(TIER_WORD)
			out.append_array(_numerals())
			for meter in RunTier.meters(_shown_tier(), _run_world()):
				out.append(String(meter["name"]))
			if _explained_tier() >= 0:
				out.append_array(RunTier.contract_lines(_explained_tier()))
		if _interactive:
			out.append_array(_active_override_names())
	return out


func _looked_tier() -> int:
	return _looked if _tier_buttons.has(_looked) else -1


# The rung whose meaning is written out. Where the rung is the only question, always one.
func _explained_tier() -> int:
	return _shown_tier() if _only_shift else _looked_tier()


func _look(tier: int) -> void:
	_looked = tier
	queue_redraw()


func _look_away(tier: int, by_mouse: bool) -> void:
	var pip: Button = _tier_buttons.get(tier)
	if _looked == tier and pip != null and is_instance_valid(pip) and not (pip.has_focus() if by_mouse else pip.is_hovered()):
		_looked = _focused_tier()
	queue_redraw()


func _focused_tier() -> int:
	for tier in _tier_buttons:
		if is_instance_valid(_tier_buttons[tier]) and _tier_buttons[tier].has_focus():
			return tier
	return -1


func _shown_tier() -> int:
	var looked := _looked_tier()
	return looked if looked >= 0 else _run.selected_run_tier()


func _numerals() -> PackedStringArray:
	var tiers := [_run.selected_run_tier()]
	if _looked_tier() >= 0 and not _looked_tier() in tiers:
		tiers.append(_looked_tier())
	tiers.sort()
	return PackedStringArray(tiers.map(func(tier): return str(tier)))


func ladder_open() -> bool:
	return RunTier.top_unlocked(_profile) >= RunTier.HARD


func _held_words() -> String:
	return "How hard: %d, held for this run" % _run.selected_run_tier()


func offered_tiers() -> Array:
	return StartPicks.offered_tiers(_profile)


func tier_button(tier: int) -> Button:
	return _tier_buttons.get(tier)


func ladder_shown() -> bool:
	return _interactive and visible and _run != null and ladder_open() and _run.run_tier_open()


func _ladder_width() -> float:
	var row := UiDraw.width(TIER_WORD, UiTokens.BODY) + GAP + _pips_width()
	return row if _only_shift else row + 40.0 + KEY + GAP + REROLL_SIZE.x


func _pips_width() -> float:
	return (RunTier.TOP + 1) * RUNG + RunTier.TOP * RUNG_GAP


func _pip_centre(tier: int) -> Vector2:
	var left := (size.x - _ladder_width()) * 0.5 + UiDraw.width(TIER_WORD, UiTokens.BODY) + GAP
	return Vector2(left + RUNG * 0.5 + tier * (RUNG + RUNG_GAP), _controls_top() + LADDER_ROW)


func _button(at: Vector2, extent_value: Vector2, words: String, action: Callable) -> Button:
	var button := Button.new()
	button.position = at
	button.size = extent_value
	button.text = words
	button.pressed.connect(action)
	add_child(button)
	return button


func _label(words: String, y: float) -> void:
	var label := Label.new()
	label.text = words
	label.position = Vector2(0.0, y)
	label.size = Vector2(size.x, 28.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", UiTokens.BODY)
	add_child(label)


func _reroll(y: float, centred := false) -> void:
	var alone := centred and _briefing
	var x := size.x * 0.5 - 80.0 if alone else size.x * 0.5 + 122.0
	_reroll_at(Vector2(x, y + 60.0), Vector2(160.0 if alone else REROLL_SIZE.x, REROLL_SIZE.y))


func _reroll_at(at: Vector2, extent_value: Vector2) -> void:
	var btn := ChoiceButton.new("reroll", "", "Reroll")
	btn.position = at
	btn.size = extent_value
	btn.custom_minimum_size = extent_value
	btn.add_theme_font_size_override("font_size", UiTokens.BODY)
	btn.pressed.connect(func(): reroll_requested.emit())
	btn.focus_entered.connect(queue_redraw)
	btn.focus_exited.connect(queue_redraw)
	btn.disabled = _rerolls <= 0
	add_child(btn)
	reroll_button = btn


func _controls() -> void:
	var held := _focused_tier()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_tier_buttons.clear()
	_looked = -1
	_tile_buttons.clear()
	reroll_button = null
	go_button = null
	if not _interactive or not visible:
		return
	for index in _tiles.size():
		var rect := _tile_rects[index]
		var button := _button(rect.position, rect.size, "", func(): pick_requested.emit(index))
		button.flat = true
		if _briefing:
			button.accessibility_name = _tiles[index].name
			button.accessibility_description = (" ".join(_faces[index].effect) + " " + _faces[index].extra).strip_edges()
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			for state in ["hover", "pressed", "focus", "hover_pressed"]:
				button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		else:
			button.tooltip_text = "Take " + String(_tiles[index].name)
		button.mouse_entered.connect(queue_redraw)
		button.mouse_exited.connect(queue_redraw)
		button.focus_entered.connect(queue_redraw)
		button.focus_exited.connect(queue_redraw)
		_tile_buttons.append(button)
	var y := _controls_top()
	if not ladder_open():
		_label(UNLOCK_WORDS, y)
		_reroll(y, true)
		return
	if not _run.run_tier_open():
		_label(_held_words(), y)
		_reroll(y, true)
		return
	for tier_value in offered_tiers():
		var pip := _button(_pip_centre(tier_value) - Vector2(RUNG, RUNG) * 0.5, Vector2(RUNG, RUNG), "", func(): tier_requested.emit(tier_value))
		pip.flat = true
		pip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		pip.focus_entered.connect(_look.bind(tier_value))
		pip.mouse_entered.connect(_look.bind(tier_value))
		pip.focus_exited.connect(_look_away.bind(tier_value, false))
		pip.mouse_exited.connect(_look_away.bind(tier_value, true))
		_tier_buttons[tier_value] = pip
	if _only_shift and held < 0:
		held = _run.selected_run_tier()
	if held >= 0 and _tier_buttons.has(held) and is_inside_tree():
		_tier_buttons[held].grab_focus()
	if _only_shift:
		_go_button()
		return
	var last := _pip_centre(RunTier.TOP)
	_reroll_at(Vector2(last.x + RUNG * 0.5 + 40.0 + KEY + GAP, last.y - REROLL_SIZE.y * 0.5), REROLL_SIZE)


func _go_button() -> void:
	go_button = ChoiceButton.new("go", "key_enter", "Start")
	go_button.position = Vector2((size.x - GO_SIZE.x) * 0.5, _controls_top() + GO_ROW)
	go_button.size = GO_SIZE
	go_button.custom_minimum_size = GO_SIZE
	go_button.focus_mode = Control.FOCUS_NONE
	go_button.add_theme_font_size_override("font_size", UiTokens.BODY)
	go_button.pressed.connect(_go)
	add_child(go_button)
	go_button.set_key("pad_a" if Glyphs.is_pad() else "key_enter")


# On with the rung the row stands on.
func _go() -> void:
	tier_requested.emit(_focused_tier() if _focused_tier() >= 0 else _run.selected_run_tier())


func _focus_ring() -> Array:
	var ring: Array = _tile_buttons.duplicate()
	var tiers: Array = _tier_buttons.keys()
	tiers.sort()
	ring.append_array(tiers.map(func(tier): return _tier_buttons[tier]))
	ring.append(reroll_button)
	return ring.filter(func(button): return button != null and is_instance_valid(button) and not button.disabled)


func step_focus(direction: int) -> void:
	var ring := _focus_ring()
	if _under_kit or ring.is_empty() or not visible:
		return
	var at := ring.find(get_viewport().gui_get_focus_owner())
	var next := clampi(at + direction, 0, ring.size() - 1)
	if at < 0:
		next = 0 if direction >= 0 else ring.size() - 1
	ring[next].grab_focus()


func focused_tile() -> int:
	for i in _tile_buttons.size():
		if _tile_buttons[i].has_focus():
			return i
	return -1


func confirm(pad := false) -> void:
	if _under_kit or not visible or not is_inside_tree():
		return
	var held := get_viewport().gui_get_focus_owner()
	if held is BaseButton and is_ancestor_of(held) and not (held as BaseButton).disabled:
		(held as BaseButton).pressed.emit()
	elif pad:
		step_focus(1)


func _focus_key(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_A, KEY_W:
				step_focus(-1)
				return true
			KEY_D, KEY_S:
				step_focus(1)
				return true
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		step_focus(-1)
		return true
	if event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		step_focus(1)
		return true
	if event.is_action_pressed("ui_accept"):
		confirm(event is InputEventJoypadButton)
		return true
	return false


func _input(event: InputEvent) -> void:
	if _under_kit or not _interactive or not visible:
		return
	if covered.is_valid() and covered.call():
		return
	if _briefing and _only_shift and event.is_action_pressed("ui_cancel"):
		_go()
		get_viewport().set_input_as_handled()
		return
	if _briefing and _focus_key(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if _only_shift:
		return
	if key >= KEY_1 and key <= KEY_3:
		pick_requested.emit(key - KEY_1)
	elif key == KEY_V:
		reroll_requested.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func drawn_marks() -> Dictionary:
	return _drawn.duplicate(true)


func _process(delta: float) -> void:
	if _under_kit:
		return
	if _pad != Glyphs.is_pad():
		_pad = Glyphs.is_pad()
		if go_button != null:
			go_button.set_key("pad_a" if _pad else "key_enter")
		queue_redraw()
	if UiTokens.reduced_motion or FlashGuard.on:
		if _glint != 0.0 or _deal < DEAL_TIME + STAGGER * 2.0:
			_glint = 0.0
			_deal = DEAL_TIME + STAGGER * 2.0
			queue_redraw()
		return
	if _deal < DEAL_TIME + STAGGER * 2.0:
		_deal += delta
		queue_redraw()
	if _tile_buttons.any(func(tile): return tile.has_focus() or tile.is_hovered()):
		_glint = fmod(_glint + delta, KitArt.GLINT_PERIOD)
		queue_redraw()
	else:
		_glint = 0.0


func _part_key(index: int) -> String:
	if not _pad:
		return KEYS[index]
	var current := focused_tile()
	if current < 0:
		var owner_control := get_viewport().gui_get_focus_owner()
		# The first pad press lands on the first card. Tiers and Reroll
		# follow all three cards in the focus order.
		current = _tiles.size() if owner_control != null and is_ancestor_of(owner_control) else 0
	if current == index:
		return "pad_a"
	return "pad_dl" if index < current else "pad_dr"


func _draw() -> void:
	_drawn = {"frames": [], "gauges": []}
	var k := _k()
	var h := _tile_height()
	for index in _tiles.size():
		var tile: Dictionary = _tiles[index]
		var rect := _tile_rects[index]
		var tile_state := "normal"
		if index < _tile_buttons.size() and is_instance_valid(_tile_buttons[index]):
			if _tile_buttons[index].has_focus():
				tile_state = "focus"
			elif _tile_buttons[index].is_hovered() and not (_briefing and _pad):
				tile_state = "hover"
		if not _tile_plates.has(tile_state):
			_tile_plates[tile_state] = PageShell.button_nine_patch(UiTokens.Hand.KEEPER, tile_state)
		if _briefing and not UiTokens.reduced_motion and not FlashGuard.on:
			var t := clampf((_deal - STAGGER * index) / DEAL_TIME, 0.0, 1.0)
			rect.position.y += roundf(22.0 * pow(1.0 - t, 3.0))
		PageShell.draw_plate_box(self, _tile_plates[tile_state], rect)
		_put_frame(_frames[index], rect)
		if _briefing:
			PartCard.draw_face(self, rect, _faces[index], tile.name, _part_key(index), tile_state != "normal", _glint)
			continue
		var mid := h * 0.5
		var cx := rect.position.x + PAD * k
		Keycap.draw(self, Vector2(cx + KEY * k * 0.5, mid), tile["key"], Palette.SAND, KEY * k)
		cx += (KEY + GAP) * k
		draw_texture_rect(Icons.texture(tile["icon"]), Rect2(Vector2(cx, mid - ICON * k * 0.5), Vector2(ICON, ICON) * k), false,
			Icons.tint(tile["icon"], _color))
		cx += (ICON + GAP) * k
		var effect := String(tile.get("effect", ""))
		if effect == "":
			UiDraw.text(self, cx, mid, String(tile["name"]), int(FONT * k), _color)
		else:
			UiDraw.text(self, cx, mid - NAME_RISE * k, String(tile["name"]), int(FONT * k), _color)
			UiDraw.text(self, cx, mid + EFFECT_DROP * k, effect, int(EFFECT_FONT * k), Palette.SAND)
	if is_instance_valid(reroll_button) and (not _briefing or not _pad or reroll_button.has_focus()):
		var cap := reroll_button.position + Vector2(-KEY * 0.5 - GAP, reroll_button.size.y * 0.5)
		var key := "pad_a" if _briefing and _pad else REROLL_KEY
		Keycap.draw(self, cap, key, Color(Palette.SAND, 0.4 if reroll_button.disabled else 1.0), KEY)
	if ladder_shown():
		_draw_ladder()
	var overrides := _active_override_names()
	if _interactive and not overrides.is_empty():
		var ov_line := "   ".join(overrides)
		var ov_y := size.y - 14.0
		UiDraw.text(self, (size.x - UiDraw.width(ov_line, CONTRACT_FONT)) * 0.5, ov_y, ov_line, CONTRACT_FONT, Palette.AMBER)
	for i in 0 if _only_shift else StartPicks.REROLLS:
		if _briefing and is_instance_valid(reroll_button):
			var centre := reroll_button.position + Vector2(reroll_button.size.x + 24.0 + i * 34.0, reroll_button.size.y * 0.5)
			PartCard.draw_reroll(self, centre, i < _rerolls)
			continue
		var at := Vector2(size.x * 0.5 + (i - (StartPicks.REROLLS - 1) * 0.5) * PIP * k * 3.0, h + PIP * k * 1.5)
		if i < _rerolls:
			draw_circle(at, PIP * k, _color)
		else:
			draw_arc(at, PIP * k, 0.0, TAU, 16, Color(_color, 0.5), 1.5)


func _put_frame(box: StyleBox, rect: Rect2) -> void:
	draw_style_box(box, rect)
	_drawn.frames.append(box)


func _draw_ladder() -> void:
	var row_y := _controls_top() + LADDER_ROW
	var selected: int = _run.selected_run_tier()
	var looked := _looked_tier()
	var top := RunTier.top_unlocked(_profile)
	UiDraw.text(self, _pip_centre(0).x - RUNG * 0.5 - GAP - UiDraw.width(TIER_WORD, UiTokens.BODY), row_y, TIER_WORD, UiTokens.BODY, Palette.SAND)
	for tier in RunTier.TOP + 1:
		var at := _pip_centre(tier)
		var numeral := str(tier) if tier == selected or tier == looked else ""
		var ink := Palette.SAND
		if tier == selected:
			draw_circle(at, RUNG * 0.5, _color)
			draw_arc(at, RUNG * 0.5 + 4.0, 0.0, TAU, 32, _color, 2.0)
			ink = Palette.CHARCOAL
		elif tier <= top:
			draw_circle(at, RUNG * 0.5, Color(Palette.CHARCOAL, 0.88))
			draw_arc(at, RUNG * 0.5, 0.0, TAU, 32, Palette.SAND, 2.0)
			if tier == looked:
				draw_arc(at, RUNG * 0.5 + 4.0, 0.0, TAU, 32, Palette.SAND, 2.0)
		else:
			draw_arc(at, RUNG * 0.5, 0.0, TAU, 32, Color(Palette.SAND, 0.3), 1.5)
			ink = Color(Palette.SAND, 0.3)
		var font := UiFonts.bold()
		var base := Vector2(at.x - UiDraw.width(numeral, RUNG_FONT) * 0.5, at.y + (font.get_ascent(RUNG_FONT) - font.get_descent(RUNG_FONT)) * 0.5)
		draw_string(font, base, numeral, HORIZONTAL_ALIGNMENT_LEFT, -1, RUNG_FONT, ink)
	if _only_shift:
		for side in 2:
			var key: String = SIDE_KEYS[side][1 if Glyphs.is_pad() else 0]
			var end := _pip_centre(RunTier.TOP if side == 1 else 0)
			# The row's word stands on the left, so that key goes before it.
			var x_at := end.x + RUNG if side == 1 else end.x - RUNG * 0.5 - GAP * 2.0 - UiDraw.width(TIER_WORD, UiTokens.BODY) - KEY * 0.5
			Keycap.draw(self, Vector2(x_at + (GAP if side == 1 else 0.0), row_y), key, Palette.SAND, KEY)
	var meters := RunTier.meters(_shown_tier(), _run_world())
	var total := METER_GAP * (meters.size() - 1)
	for meter in meters:
		total += UiDraw.width(String(meter["name"]), METER_FONT) + GAP + METER_BAR.x
	var x := (size.x - total) * 0.5
	var y := _controls_top() + METER_ROW
	for meter in meters:
		x += UiDraw.text(self, x, y, String(meter["name"]), METER_FONT, Palette.SAND) + GAP
		var bar := Rect2(Vector2(x, y - METER_BAR.y * 0.5), METER_BAR)
		var colour: Color = UiTokens.hand(UiTokens.Hand.KEEPER).ink if meter["yours"] else Palette.HAZARD
		_drawn.gauges.append(colour)
		var fill := clampf(float(meter["fill"]), 0.0, 1.0)
		var mark := clampf(float(meter["base"]), 0.0, 1.0)
		UiDraw.bar(self, bar, minf(fill, mark), Color(colour, 0.4))
		if fill > mark:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * mark, 0.0), Vector2(bar.size.x * (fill - mark), bar.size.y)), colour)
		elif fill < mark:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * fill, 0.0), Vector2(bar.size.x * (mark - fill), bar.size.y)), Palette.HAZARD, false, 1.5)
		draw_line(bar.position + Vector2(bar.size.x * mark, -3.0), bar.position + Vector2(bar.size.x * mark, bar.size.y + 3.0), Palette.SAND, 2.0)
		x += METER_BAR.x + METER_GAP
	if _explained_tier() >= 0:
		var lines := RunTier.contract_lines(_explained_tier())
		for i in lines.size():
			var line_y := _controls_top() + CONTRACT_ROW + i * CONTRACT_STEP
			# What it means first and larger, then its numbers.
			var font_size := METER_FONT if i == 0 else CONTRACT_FONT
			UiDraw.text(self, (size.x - UiDraw.width(lines[i], font_size)) * 0.5, line_y, lines[i], font_size, Palette.LEDGER_CREAM if i == 0 else Palette.SAND)
