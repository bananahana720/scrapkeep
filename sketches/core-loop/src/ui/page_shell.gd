extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")


static func dress_hand_button(btn: Button, hand: int, serial: int, edge: Color, margin_v := UiTokens.GAP_S, base_border := 2.0) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box = ScrapFrame.hand_plate(hand, serial)
		box.content_margin_left = UiTokens.GAP_M
		box.content_margin_right = UiTokens.GAP_M
		box.content_margin_top = margin_v
		box.content_margin_bottom = margin_v
		box.border_color = Palette.SAND if state in ["hover", "focus"] else (Palette.AMBER if state == "pressed" else edge)
		box.border_width = 3.0 if state in ["focus", "pressed"] else base_border
		if state == "focus":
			box.bg_color = Color(box.bg_color, 0.0)
			box.rivets = false
			box.halftone = false
		btn.add_theme_stylebox_override(state, box)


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
		btn.add_theme_color_override("font_color", Palette.AMBER if tab_id == active_tab else Palette.SAND)
		btn.add_theme_color_override("font_hover_color", UiTokens.TEXT)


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
