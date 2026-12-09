extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")


class HandNinePatch extends StyleBoxTexture:
	var hand: int = UiTokens.Hand.KEEPER


class PlateBacking extends Node2D:
	var host: Control
	var hand: int = UiTokens.Hand.KEEPER
	var primary_chrome := false
	var active_tab := false
	var top_offset := 0.0
	var pad := Vector2.ZERO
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
		box.content_margin_left = pad_h
		box.content_margin_right = pad_h
		box.content_margin_top = pad_v
		box.content_margin_bottom = pad_v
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
		box.content_margin_left = left
		box.content_margin_right = right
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
		var sig := "%d:%s:%d:%d:%d:%d:%d" % [
			hand, _state_key(), int(primary_chrome), int(active_tab),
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
			if active_tab:
				return "active"
			if btn.has_focus():
				return "focus"
			if btn.is_hovered():
				return "hover"
		return "normal"

	func _draw() -> void:
		if not is_instance_valid(host):
			return
		var rect := _target_rect()
		if rect.size.x < 4.0 or rect.size.y < 4.0:
			return
		var state := _state_key()
		if primary_chrome:
			_draw_primary_hero(rect, state)
			return
		var plate_box := _cached_box(hand, state)
		draw_style_box(plate_box, rect)
		var is_alert: bool = bool(host.get("alert")) if "alert" in host else false
		var is_waiting: bool = bool(host.get("waiting")) if "waiting" in host else false
		if is_alert:
			draw_rect(rect.grow(-4.0), UiTokens.ALERT, false, 2.5)
		elif is_waiting:
			draw_rect(rect.grow(-4.0), Palette.AMBER, false, 2.5)
		elif active_tab:
			_draw_tab_active_accent(rect)
		elif state == "focus" or state == "hover":
			var rim := Palette.AMBER if state == "focus" else Color(Palette.SAND, 0.72)
			draw_rect(rect.grow(-5.0), rim, false, 2.0 if state == "focus" else 1.5)
			if state == "focus":
				_draw_diamond(Vector2(rect.position.x + 8.0, rect.get_center().y), 3.5, Palette.AMBER)
				_draw_diamond(Vector2(rect.end.x - 8.0, rect.get_center().y), 3.5, Palette.AMBER)

	func _draw_primary_hero(rect: Rect2, state: String) -> void:
		var fleet_state := "disabled" if state == "disabled" else ("hover" if state in ["hover", "focus"] else "normal")
		draw_style_box(_cached_box(UiTokens.Hand.FLEET, fleet_state), rect)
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
		var inset := 10.0
		draw_rect(Rect2(rect.position.x + inset, rect.end.y - 5.0, maxf(8.0, rect.size.x - inset * 2.0), 3.0), bar_color, true)
		_draw_diamond(Vector2(rect.position.x + 8.0, rect.get_center().y), 3.0, bar_color)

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


static func dress_hand_button(btn: Button, hand: int, _serial: int, edge: Color, margin_v := UiTokens.GAP_S, _base_border := 2.0) -> void:
	var highlighted := edge == Palette.AMBER
	for state in ["normal", "hover", "pressed", "disabled"]:
		var use_state: String = "active" if (state == "normal" and highlighted) else state
		var box := button_nine_patch(hand, use_state, UiTokens.GAP_L, UiTokens.GAP_L, margin_v, margin_v)
		btn.add_theme_stylebox_override(state, box)
	btn.add_theme_stylebox_override("focus", UiTokens.focus_ring(UiTokens.GAP_L))
	if not btn.has_meta("_hand_btn_hooked"):
		btn.set_meta("_hand_btn_hooked", true)
		btn.set_meta("_hand_btn_hand", hand)
		btn.set_meta("_hand_btn_highlighted", highlighted)
		btn.draw.connect(func():
			var h: int = int(btn.get_meta("_hand_btn_hand", UiTokens.Hand.KEEPER))
			var hi: bool = bool(btn.get_meta("_hand_btn_highlighted", false))
			var active: bool = bool(btn.get_meta("_hand_tab_active", false))
			var rect := Rect2(Vector2.ZERO, btn.size)
			if rect.size.x < 8.0 or rect.size.y < 8.0:
				return
			if active:
				var bar_c := Palette.ANCIENT if h == UiTokens.Hand.OLD_WORKS else Palette.AMBER
				btn.draw_rect(Rect2(10.0, rect.size.y - 5.0, maxf(8.0, rect.size.x - 20.0), 3.0), bar_c, true)
				btn.draw_rect(rect.grow(-4.0), Color(bar_c, 0.72), false, 1.5)
			elif hi:
				var hi_c := Palette.ANCIENT if h == UiTokens.Hand.OLD_WORKS else Palette.AMBER
				btn.draw_rect(rect.grow(-4.0), Color(hi_c, 0.78), false, 1.8)
			elif btn.is_hovered() and not btn.disabled:
				btn.draw_rect(rect.grow(-4.0), Color(Palette.SAND, 0.6), false, 1.5))
		btn.mouse_entered.connect(btn.queue_redraw)
		btn.mouse_exited.connect(btn.queue_redraw)
	else:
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
	dress_hand_button(btn, hand, serial, UiTokens.HANDS[hand].edge, UiTokens.GAP_XS if hand == UiTokens.Hand.KEEPER else UiTokens.GAP_S, 1.5 if hand == UiTokens.Hand.KEEPER else 2.0)
	return btn


static func sync_tabs(tab_buttons: Dictionary, active_tab: String) -> void:
	for tab_id in tab_buttons:
		var btn: Button = tab_buttons[tab_id]
		var on: bool = tab_id == active_tab
		btn.set_meta("_hand_tab_active", on)
		var hand: int = int(btn.get_meta("_hand_btn_hand", UiTokens.Hand.KEEPER))
		var margin_v := UiTokens.GAP_XS if hand == UiTokens.Hand.KEEPER else UiTokens.GAP_S
		btn.add_theme_stylebox_override("normal", button_nine_patch(hand, "active" if on else "normal", UiTokens.GAP_L, UiTokens.GAP_L, margin_v, margin_v))
		btn.add_theme_color_override("font_color", Palette.AMBER if on else Palette.SAND)
		btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)
		btn.queue_redraw()


static func step_tab(tabs: Array, active_tab: String, delta: int) -> String:
	var idx := tabs.find(active_tab)
	return String(tabs[posmod((0 if idx < 0 else idx) + delta, tabs.size())])


static func focus_ring_overlay(control: Control, color := Palette.AMBER, width := 2) -> void:
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color.TRANSPARENT
	ring.border_color = color
	ring.set_border_width_all(width)
	control.draw.connect(func():
		if control.has_focus():
			control.draw_style_box(ring, Rect2(Vector2.ZERO, control.size)))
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
