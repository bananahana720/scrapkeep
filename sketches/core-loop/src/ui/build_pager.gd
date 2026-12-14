extends HBoxContainer

const Glyphs := preload("res://src/ui/glyphs.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


class PageButton extends Button:
	var up: bool
	var pad: bool

	func _init(previous: bool) -> void:
		up = previous
		name = "PageUp" if up else "PageDown"
		accessibility_name = "Page up" if up else "Page down"
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(104.0, UiTokens.TARGET)
		flat = true

	func _draw() -> void:
		var ink := UiTokens.TEXT
		if disabled:
			ink = UiTokens.disabled(ink)
		elif is_hovered():
			ink = UiTokens.ACCENT
		var key := "key_pgup" if up else "key_pgdn"
		if pad:
			key = "pad_lb" if up else "pad_rb"
		var p := size * 0.5
		Keycap.draw(self, p - Vector2(13.0, 0.0), key, ink)
		var at := p + Vector2(30.0, 0.0)
		var rise := -4.0 if up else 4.0
		draw_polyline(PackedVector2Array([at + Vector2(-7, -rise), at + Vector2(0, rise), at + Vector2(7, -rise)]), ink, 3.0, true)


var _scroll: ScrollContainer
var _up := PageButton.new(true)
var _down := PageButton.new(false)


func _init(list: ScrollContainer) -> void:
	name = "BuildPager"
	_scroll = list
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", UiTokens.GAP_XS)
	add_child(_up)
	add_child(_down)
	_up.pressed.connect(_turn.bind(-1))
	_down.pressed.connect(_turn.bind(1))
	var bar := list.get_v_scroll_bar()
	bar.visibility_changed.connect(_sync)
	bar.changed.connect(_sync)
	bar.value_changed.connect(func(_value): _sync())
	use_pad(Glyphs.is_pad())
	_sync()


func use_pad(pad: bool) -> void:
	if _up.pad != pad:
		for button in [_up, _down]:
			button.pad = pad
			button.queue_redraw()


func _sync() -> void:
	var bar := _scroll.get_v_scroll_bar()
	visible = bar.visible and bar.page > 0.0 and bar.max_value > bar.page
	_up.disabled = bar.value <= bar.min_value
	_down.disabled = bar.value + bar.page >= bar.max_value


func handle(event: InputEvent) -> bool:
	if not visible or not event.is_pressed():
		return false
	var direction := 0
	if event is InputEventKey:
		use_pad(false)
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		direction = int(code == KEY_PAGEDOWN) - int(code == KEY_PAGEUP)
	elif event is InputEventJoypadButton:
		use_pad(true)
		direction = int(event.button_index == JOY_BUTTON_RIGHT_SHOULDER) - int(event.button_index == JOY_BUTTON_LEFT_SHOULDER)
	if direction == 0:
		return false
	_turn(direction)
	return true


func _turn(direction: int) -> void:
	# Leave one row in common to keep the reader's place.
	_scroll.scroll_vertical += direction * maxi(1, roundi(_scroll.size.y * 0.82))
