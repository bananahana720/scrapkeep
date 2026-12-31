extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Makers := preload("res://src/ui/makers.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")


class HandNinePatch extends StyleBoxTexture:
	var hand: int = UiTokens.Hand.KEEPER


class PlateBacking extends Node2D:
	var host: Control
	var hand: int = UiTokens.Hand.KEEPER
	var primary_chrome := false
	var active_tab := false
	var highlighted := false
	var accent_override := Color.TRANSPARENT
	var top_offset := 0.0
	var pad := Vector2.ZERO
	# A piece of its own instead of the board or plate its maker would take.
	var piece := ""
	var _state_sig := ""
	var _boxes: Dictionary = {}

	static func make_hand_nine_patch(which: int, pad_h := float(UiTokens.GAP_L), pad_v := float(UiTokens.GAP_M),
			tint := Color.WHITE, width := UiTokens.EDGE, fill := true) -> HandNinePatch:
		var base := UiTokens.nine_patch(which, width, fill)
		var box := HandNinePatch.new()
		box.hand = which
		box.texture = base.texture
		box.draw_center = base.draw_center
		box.texture_margin_left = base.texture_margin_left
		box.texture_margin_right = base.texture_margin_right
		box.texture_margin_top = base.texture_margin_top
		box.texture_margin_bottom = base.texture_margin_bottom
		box.axis_stretch_horizontal = base.axis_stretch_horizontal
		box.axis_stretch_vertical = base.axis_stretch_vertical
		box.expand_margin_left = base.expand_margin_left
		box.expand_margin_right = base.expand_margin_right
		box.expand_margin_top = base.expand_margin_top
		box.expand_margin_bottom = base.expand_margin_bottom
		if Makers.pages != "":
			var _dressed := Makers.dress_box(box, "glass" if which == UiTokens.Hand.OLD_WORKS else "board")
		var floor_margin := ScrapFrame.inner_margin(which)
		box.content_margin_left = maxf(pad_h, floor_margin)
		box.content_margin_right = maxf(pad_h, floor_margin)
		box.content_margin_top = maxf(pad_v, floor_margin)
		box.content_margin_bottom = maxf(pad_v, floor_margin)
		box.modulate_color = tint
		return box

	static func make_button_nine_patch(which: int, state: String, left := float(UiTokens.GAP_M), right := float(UiTokens.GAP_M),
			top := float(UiTokens.GAP_S), bottom := float(UiTokens.GAP_S)) -> HandNinePatch:
		var tint := Color.WHITE
		match state:
			"hover":
				tint = Color(1.18, 1.15, 1.10, 1.0)
			"focus":
				tint = Color(1.24, 1.18, 1.08, 1.0)
			"pressed":
				tint = Color(1.28, 1.10, 0.86, 1.0)
			"active":
				tint = Color(1.25, 1.16, 0.98, 1.0) if which != UiTokens.Hand.OLD_WORKS else Color(1.14, 1.24, 1.18, 1.0)
			"disabled":
				tint = Color(0.68, 0.70, 0.72, 0.78)
		var box := make_hand_nine_patch(which, left, top, tint)
		if Makers.pages != "" and which != UiTokens.Hand.OLD_WORKS:
			var _dressed := Makers.dress_box(box, "switch")
		box.content_margin_left = maxf(left, float(ScrapFrame.FRAME_THICKNESS.get(which, 24.0)))
		box.content_margin_right = maxf(right, float(ScrapFrame.FRAME_THICKNESS.get(which, 24.0)))
		box.content_margin_top = top
		box.content_margin_bottom = bottom
		return box

	func _cached_box(which: int, state: String) -> HandNinePatch:
		var key := "%d:%s" % [which, state]
		if not _boxes.has(key):
			_boxes[key] = make_button_nine_patch(which, state)
		return _boxes[key]

	func _init(owner_control: Control, which: int = UiTokens.Hand.KEEPER) -> void:
		name = "HandPlateBacking"
		host = owner_control
		hand = which
		show_behind_parent = true

	func sync() -> void:
		if not is_instance_valid(host):
			return
		var rect := _target_rect()
		var sig := "%d:%s:%d:%d:%d:%d:%d:%d:%d" % [
			hand, _state_key(), int(host.has_focus()), int(primary_chrome), int(active_tab), int(highlighted),
			roundi(rect.position.y), roundi(rect.size.x), roundi(rect.size.y)
		]
		if sig != _state_sig:
			_state_sig = sig
			queue_redraw()

	func _target_rect() -> Rect2:
		if host.has_method("plate_rect"):
			var r: Rect2 = host.plate_rect()
			return r.grow_individual(pad.x, pad.y, pad.x, pad.y)
		return Rect2(Vector2(-pad.x, top_offset - pad.y), Vector2(host.size.x + pad.x * 2.0, maxf(0.0, host.size.y - top_offset + pad.y * 2.0)))

	func _state_key() -> String:
		if host is BaseButton:
			var btn := host as BaseButton
			if btn.disabled:
				return "disabled"
			if btn.button_pressed:
				return "pressed"
			if active_tab or highlighted:
				return "active"
			if btn.has_focus():
				return "focus"
			if btn.is_hovered():
				return "hover"
		return "normal"

	static func draw_scaled_box(canvas: CanvasItem, box: StyleBox, rect: Rect2) -> void:
		var min_side := minf(rect.size.x, rect.size.y)
		if min_side < 64.0 and min_side > 1.0:
			var s := clampf(min_side / 64.0, 0.35, 1.0)
			canvas.draw_set_transform(rect.position, 0.0, Vector2(s, s))
			canvas.draw_style_box(box, Rect2(Vector2.ZERO, rect.size / s))
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			canvas.draw_style_box(box, rect)

	func _draw() -> void:
		if not is_instance_valid(host):
			return
		var rect := _target_rect()
		if rect.size.x < 4.0 or rect.size.y < 4.0:
			return
		var state := _state_key()
		if Makers.pages != "":
			_draw_made(rect, state)
			return
		if primary_chrome:
			_draw_primary_hero(rect, state)
			return
		var plate_box := _cached_box(hand, state)
		draw_scaled_box(self, plate_box, rect)
		if _draw_standing(rect):
			return
		if state == "focus" or state == "hover" or highlighted:
			var default_hi := Palette.ANCIENT if hand == UiTokens.Hand.OLD_WORKS else Palette.AMBER
			var focus_c := accent_override if accent_override.a > 0.0 else default_hi
			var rim := focus_c if (state == "focus" or highlighted) else Color(Palette.SAND, 0.72)
			_draw_corner_safe_frame(rect, rim, 2.2 if (state == "focus" or highlighted) else 1.5, state == "focus")

	# What the host is, whatever the hand does to it.
	func _draw_standing(rect: Rect2) -> bool:
		if "alert" in host and host.get("alert"):
			_draw_corner_safe_frame(rect, UiTokens.ALERT, 2.5, false)
		elif "waiting" in host and host.get("waiting"):
			_draw_corner_safe_frame(rect, Palette.AMBER, 2.5, false)
		elif active_tab:
			_draw_tab_active_accent(rect)
		else:
			return false
		return true

	# True while the made look draws the full focus ring, on a locked or pinned row too.
	func rings() -> bool:
		return highlighted or (host is BaseButton and host.has_focus())

	# A panel is a board in its frame; whatever can be pressed is a plate screwed onto it.
	func _draw_made(rect: Rect2, state: String) -> void:
		var company := hand == UiTokens.Hand.OLD_WORKS
		var pressable := host is BaseButton
		var lit := state in ["focus", "pressed", "active"] or highlighted
		var light := 1.22 if lit else (1.10 if state == "hover" else (0.66 if state == "disabled" else 0.94))
		var tone := Color(light, light, light) if pressable else Color.WHITE
		if piece != "":
			Makers.draw(self, piece, rect, tone)
		elif primary_chrome:
			Makers.draw(self, "plate", rect, Color(tone.r * 1.05, tone.g * 0.72, tone.b * 0.34))
		else:
			Makers.draw(self, "glass" if company else ("switch" if pressable else "board"), rect, tone)
		var _stands := _draw_standing(rect)
		if rings():
			Makers.draw_focus(self, rect.grow(-4.0), 7.0)
		elif state == "hover":
			Makers.draw_focus(self, rect.grow(-4.0), 7.0, 0.45)

	func _corner_clear(rect: Rect2) -> float:
		var s := clampf(minf(rect.size.x, rect.size.y) / 64.0, 0.35, 1.0)
		var base := 34.0 * s if hand == UiTokens.Hand.ROGUE else 24.0 * s
		return clampf(base, 12.0, rect.size.x * 0.32)

	func _draw_corner_safe_frame(rect: Rect2, color: Color, width: float, with_pips: bool) -> void:
		var s := clampf(minf(rect.size.x, rect.size.y) / 64.0, 0.35, 1.0)
		var inset := clampf(5.0 * s, 2.5, 6.0)
		var clear_x := _corner_clear(rect)
		var x0 := rect.position.x + clear_x
		var x1 := rect.end.x - clear_x
		if x1 > x0 + 4.0:
			draw_line(Vector2(x0, rect.position.y + inset), Vector2(x1, rect.position.y + inset), color, width)
			draw_line(Vector2(x0, rect.end.y - inset), Vector2(x1, rect.end.y - inset), color, width)
		var clear_y := clampf(32.0 * s if hand == UiTokens.Hand.ROGUE else 22.0 * s, 10.0, rect.size.y * 0.42)
		var y0 := rect.position.y + clear_y
		var y1 := rect.end.y - clear_y
		if y1 > y0 + 6.0:
			draw_line(Vector2(rect.position.x + inset, y0), Vector2(rect.position.x + inset, y1), color, width)
			draw_line(Vector2(rect.end.x - inset, y0), Vector2(rect.end.x - inset, y1), color, width)
		if with_pips and hand != UiTokens.Hand.ROGUE and rect.size.y >= 44.0:
			var pip_r := clampf(3.2 * s, 2.0, 3.5)
			var px := clampf(9.0 * s, 5.0, 10.0)
			_draw_diamond(Vector2(rect.position.x + px, rect.get_center().y), pip_r, color)
			_draw_diamond(Vector2(rect.end.x - px, rect.get_center().y), pip_r, color)

	func _draw_primary_hero(rect: Rect2, state: String) -> void:
		var fleet_state := "disabled" if state == "disabled" else ("hover" if state in ["hover", "focus"] else "normal")
		draw_scaled_box(self, _cached_box(UiTokens.Hand.FLEET, fleet_state), rect)
		var inner := rect.grow(-6.0)
		var core := Palette.AMBER
		if state == "hover" or state == "focus":
			core = Palette.AMBER.lightened(0.14)
		elif state == "pressed":
			core = Palette.AMBER.darkened(0.08)
		elif state == "disabled":
			core = Color(Palette.AMBER, 0.55)
		draw_rect(inner, core, true)
		draw_rect(inner, Color(UiTokens.INK, 0.55), false, 1.5)
		var tick_ink := Color(UiTokens.INK, 0.35)
		var rx := inner.end.x - 10.0
		var mid_y := inner.get_center().y
		_draw_diamond(Vector2(rx, mid_y), 4.0, Color(UiTokens.INK, 0.78))
		_draw_diamond(Vector2(rx, mid_y), 1.8, core)
		for i in 4:
			var tx := rx - 12.0 - i * 6.0
			if tx > inner.position.x + inner.size.x * 0.65:
				var th := 4.0 if i % 2 == 0 else 2.5
				draw_line(Vector2(tx, inner.position.y + 1.5), Vector2(tx, inner.position.y + 1.5 + th), tick_ink, 1.5)
				draw_line(Vector2(tx, inner.end.y - 1.5), Vector2(tx, inner.end.y - 1.5 - th), tick_ink, 1.5)

	func _draw_tab_active_accent(rect: Rect2) -> void:
		var bar_color := Palette.ANCIENT if hand == UiTokens.Hand.OLD_WORKS else Palette.AMBER
		var clear_x := _corner_clear(rect)
		var x0 := rect.position.x + clear_x
		var x1 := rect.end.x - clear_x
		if x1 > x0 + 6.0:
			draw_rect(Rect2(x0, rect.end.y - 6.0, x1 - x0, 3.0), bar_color, true)
			draw_line(Vector2(x0, rect.position.y + 4.5), Vector2(x1, rect.position.y + 4.5), Color(bar_color, 0.7), 1.5)
		if hand != UiTokens.Hand.ROGUE:
			_draw_diamond(Vector2(rect.position.x + 8.0, rect.get_center().y), 2.8, bar_color)

	func _draw_diamond(center: Vector2, r: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0.0, -r), center + Vector2(r, 0.0),
			center + Vector2(0.0, r), center + Vector2(-r, 0.0)]), color)


static func hand_nine_patch(hand: int, pad_h := float(UiTokens.GAP_L), pad_v := float(UiTokens.GAP_M),
		tint := Color.WHITE, width := UiTokens.EDGE, fill := true) -> HandNinePatch:
	return PlateBacking.make_hand_nine_patch(hand, pad_h, pad_v, tint, width, fill)


static func button_nine_patch(hand: int, state: String, left := float(UiTokens.GAP_M), right := float(UiTokens.GAP_M),
		top := float(UiTokens.GAP_S), bottom := float(UiTokens.GAP_S)) -> HandNinePatch:
	return PlateBacking.make_button_nine_patch(hand, state, left, right, top, bottom)


static func attach_plate_backing(host: Control, hand: int = UiTokens.Hand.KEEPER, top_offset := 0.0, pad := Vector2.ZERO) -> PlateBacking:
	var existing: PlateBacking = host.get_meta("_hand_plate_backing", null) if host.has_meta("_hand_plate_backing") else null
	if existing != null and is_instance_valid(existing):
		existing.hand = hand
		existing.top_offset = top_offset
		existing.pad = pad
		existing.sync()
		return existing
	var backing := PlateBacking.new(host, hand)
	backing.top_offset = top_offset
	backing.pad = pad
	host.add_child(backing, false, Node.INTERNAL_MODE_BACK)
	host.set_meta("_hand_plate_backing", backing)
	host.resized.connect(backing.sync)
	if host is BaseButton:
		host.mouse_entered.connect(backing.sync)
		host.mouse_exited.connect(backing.sync)
		host.focus_entered.connect(backing.sync)
		host.focus_exited.connect(backing.sync)
		host.button_down.connect(backing.sync)
		host.button_up.connect(backing.sync)
	backing.sync()
	return backing


static func dress_hand_panel(panel: PanelContainer, hand: int, pad_h := float(UiTokens.GAP_L), pad_v := float(UiTokens.GAP_M),
		tint := Color.WHITE) -> void:
	panel.theme_type_variation = StringName(UiTokens.HAND_VARIATIONS[hand])
	panel.add_theme_stylebox_override("panel", hand_nine_patch(hand, pad_h, pad_v, tint))


static func draw_plate_box(canvas: CanvasItem, box: StyleBox, rect: Rect2) -> void:
	PlateBacking.draw_scaled_box(canvas, box, rect)


static func _transparent_button_box(left: float, right: float, top: float, bottom: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.bg_color = Color.TRANSPARENT
	box.border_color = Color.TRANSPARENT
	box.set_border_width_all(0)
	box.content_margin_left = left
	box.content_margin_right = right
	box.content_margin_top = top
	box.content_margin_bottom = bottom
	return box


static func hush_radio_toasts(page: Control) -> void:
	var host := page.get_parent()
	while host != null and host.get("game") == null:
		host = host.get_parent()
	if host == null:
		return
	var game = host.get("game")
	if game.get("hud") == null:
		return
	game.ctx.screen_busy.add_source(page.is_visible_in_tree)
	# The dial draws on the HUD, but new takes and records occupy separate corner layers.
	var hidden: Array[CanvasLayer] = []
	var dial_alpha: Array[float] = []
	var dial: Control = game.radio_deck.dial if game.get("radio_deck") != null else null
	var restore := func():
		for layer in hidden:
			if is_instance_valid(layer):
				layer.show()
		hidden.clear()
		if is_instance_valid(dial) and not dial_alpha.is_empty():
			dial.modulate.a = dial_alpha.pop_back()
	var sync := func():
		if not page.is_visible_in_tree():
			restore.call()
			return
		for layer in game.hud.get_children():
			if layer is CanvasLayer and layer.layer == game.hud.ACH_LAYER and layer.visible:
				hidden.append(layer)
				layer.hide()
		if is_instance_valid(dial) and dial_alpha.is_empty():
			dial_alpha.append(dial.modulate.a)
			dial.modulate.a = 0.0
	page.visibility_changed.connect(sync)
	page.tree_exiting.connect(restore)
	sync.call()


# The room a plate's rivets take beside the words.
const MADE_RIVETS := 14.0


static func dress_inset_row(btn: Button, active := false, pad_v := UiTokens.GAP_S, left := UiTokens.GAP_L) -> void:
	if Makers.pages != "":
		# What can be pressed is a plate, what is locked an empty place in the board.
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			btn.add_theme_stylebox_override(state, _transparent_button_box(left + MADE_RIVETS, left + MADE_RIVETS, pad_v, pad_v))
		var backing := attach_plate_backing(btn, UiTokens.Hand.KEEPER)
		backing.piece = "well" if btn.disabled else ""
		backing.active_tab = active
		backing.queue_redraw()
		return
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var raised: bool = state == "hover" or state == "pressed"
		var edge := Palette.AMBER if active or raised else Color(Palette.COPPER, 0.52)
		var box := UiTokens.plate(edge, 1)
		box.bg_color = Palette.CHARCOAL.lightened(0.10) if raised else Palette.CHARCOAL.darkened(0.32)
		box.border_width_bottom = 2
		box.content_margin_left = left
		box.content_margin_top = pad_v
		box.content_margin_bottom = pad_v
		if state == "focus":
			box.draw_center = false
			box.border_color = Palette.LEDGER_CREAM
			box.set_border_width_all(2)
		btn.add_theme_stylebox_override(state, box)


static func dress_hand_button(btn: Button, hand: int, _serial: int, edge: Color, margin_v := UiTokens.GAP_S, _base_border := 2.0,
		margin_left := -1.0, margin_right := -1.0) -> void:
	var highlighted := edge == Palette.AMBER
	var default_h := float(UiTokens.GAP_XXL) if hand == UiTokens.Hand.ROGUE else float(UiTokens.GAP_XL)
	var left := default_h if margin_left < 0.0 else margin_left
	var right := default_h if margin_right < 0.0 else margin_right
	var box := _transparent_button_box(left, right, margin_v, margin_v)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(state, box)
	var backing := attach_plate_backing(btn, hand)
	backing.highlighted = highlighted
	backing.sync()
	btn.set_meta("_hand_btn_hand", hand)
	btn.set_meta("_hand_btn_highlighted", highlighted)
	btn.queue_redraw()


static func tab_button(button_name: String, title: String, width: float, font_size: int, hand: int, serial: int) -> Button:
	var btn := Button.new()
	btn.name = button_name
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = title
	btn.add_theme_font_override("font", UiFonts.bold())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.custom_minimum_size = Vector2(width, UiTokens.TARGET)
	var h_pad := float(UiTokens.GAP_XL) if hand == UiTokens.Hand.ROGUE else float(UiTokens.GAP_L)
	dress_hand_button(btn, hand, serial, UiTokens.HANDS[hand].edge, UiTokens.GAP_XS if hand == UiTokens.Hand.KEEPER else UiTokens.GAP_S, 1.5 if hand == UiTokens.Hand.KEEPER else 2.0, h_pad, h_pad)
	return btn


static func sync_tabs(tab_buttons: Dictionary, active_tab: String) -> void:
	for tab_id in tab_buttons:
		var btn: Button = tab_buttons[tab_id]
		var on: bool = tab_id == active_tab
		btn.set_meta("_hand_tab_active", on)
		var hand: int = int(btn.get_meta("_hand_btn_hand", UiTokens.Hand.KEEPER))
		var backing := attach_plate_backing(btn, hand)
		backing.active_tab = on
		backing.sync()
		btn.add_theme_color_override("font_color", Palette.AMBER if on else Palette.SAND)
		btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
		btn.queue_redraw()


static func step_tab(tabs: Array, active_tab: String, delta: int) -> String:
	var idx := tabs.find(active_tab)
	return String(tabs[posmod((0 if idx < 0 else idx) + delta, tabs.size())])


static func focus_ring_overlay(control: Control, color := Palette.AMBER, width := 2) -> void:
	control.draw.connect(func():
		if control.has_focus():
			var rect := Rect2(Vector2.ZERO, control.size)
			if rect.size.x < 16.0 or rect.size.y < 12.0:
				return
			if Makers.pages != "":
				Makers.draw_focus(control, rect.grow_individual(-8.0, -7.0, -8.0, -7.0), 6.0)
				return
			var inset := 6.0
			var inner := rect.grow_individual(-inset, -2.0, -inset, -2.0)
			control.draw_rect(inner, Color(color, 0.10), true)
			control.draw_rect(Rect2(inner.position.x, inner.position.y, 3.0, inner.size.y), color, true)
			control.draw_line(Vector2(inner.position.x + 3.0, inner.position.y), Vector2(inner.end.x, inner.position.y), Color(color, 0.65), float(width) * 0.75)
			control.draw_line(Vector2(inner.position.x + 3.0, inner.end.y), Vector2(inner.end.x, inner.end.y), Color(color, 0.65), float(width) * 0.75))
	control.focus_entered.connect(control.queue_redraw)
	control.focus_exited.connect(control.queue_redraw)


static func clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func focus_first(host: CanvasItem, ring: Array, fallback: Control) -> void:
	if not host.is_visible_in_tree():
		return
	if not ring.is_empty() and is_instance_valid(ring[0]):
		(ring[0] as Control).grab_focus()
	elif is_instance_valid(fallback):
		fallback.grab_focus()


static func move_focus(controls: Array, viewport: Viewport, direction: int) -> void:
	if controls.is_empty():
		return
	var index := controls.find(viewport.gui_get_focus_owner())
	var next: Control = controls[0 if index < 0 else posmod(index + direction, controls.size())]
	if is_instance_valid(next):
		next.grab_focus()


static func handle_tabbed_input(host: Control, event: InputEvent, on_step_tab: Callable, on_move: Callable) -> void:
	if not host.is_visible_in_tree():
		return
	var viewport := host.get_viewport()
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		match code:
			KEY_Q:
				on_step_tab.call(-1)
				viewport.set_input_as_handled()
				return
			KEY_E:
				on_step_tab.call(1)
				viewport.set_input_as_handled()
				return
			KEY_DOWN, KEY_S:
				on_move.call(1)
				viewport.set_input_as_handled()
				return
			KEY_UP, KEY_W:
				on_move.call(-1)
				viewport.set_input_as_handled()
				return
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			on_step_tab.call(-1)
			viewport.set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			on_step_tab.call(1)
			viewport.set_input_as_handled()
			return
	if event.is_action_pressed("ui_down", true):
		on_move.call(1)
		viewport.set_input_as_handled()
	elif event.is_action_pressed("ui_up", true):
		on_move.call(-1)
		viewport.set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		var focused := viewport.gui_get_focus_owner()
		if focused is BaseButton and host.is_ancestor_of(focused) and not (focused as BaseButton).disabled:
			(focused as BaseButton).pressed.emit()
			viewport.set_input_as_handled()
