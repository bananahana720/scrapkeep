extends Control

const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const PageShell := preload("res://src/ui/page_shell.gd")


signal changed(level: float)

const STEPS := 10
const SEG_W := 12.0
const SEG_GAP := 4.0
const ARROW := 40.0
const PAD := float(UiTokens.GAP_XXL + 4.0)
const HEIGHT := UiTokens.TARGET

var bus := ""
var words := ""
var level := 0.0
var _hover := false
var _dragging := false
var _plates := {}


func _init(bus_name := "", row_words := "", width := 420.0) -> void:
	bus = bus_name
	words = row_words
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(width, HEIGHT)
	accessibility_name = row_words
	mouse_entered.connect(func():
		_hover = true
		queue_redraw())
	mouse_exited.connect(func():
		_hover = false
		_dragging = false
		queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func drawn_words() -> PackedStringArray:
	return PackedStringArray([words])


func show_level(value: float) -> void:
	if is_equal_approx(value, level):
		return
	level = value
	accessibility_description = "%d of %d" % [steps_filled(), STEPS]
	queue_redraw()


func set_level(value: float) -> void:
	var next := clampf(snappedf(value, 1.0 / STEPS), 0.0, 1.0)
	if is_equal_approx(next, level):
		return
	level = next
	accessibility_description = "%d of %d" % [steps_filled(), STEPS]
	queue_redraw()
	changed.emit(level)


func step(direction: int) -> void:
	set_level(roundf(level * STEPS + direction) / STEPS)


func steps_filled() -> int:
	return roundi(level * STEPS)


func _bar_width() -> float:
	return STEPS * SEG_W + (STEPS - 1) * SEG_GAP


func up_rect() -> Rect2:
	return Rect2(size.x - PAD - ARROW * 0.75, 0.0, ARROW, size.y)


func bar_rect() -> Rect2:
	return Rect2(up_rect().position.x - SEG_GAP * 2.0 - _bar_width(), 0.0, _bar_width(), size.y)


func down_rect() -> Rect2:
	return Rect2(bar_rect().position.x - SEG_GAP * 2.0 - ARROW, 0.0, ARROW, size.y)


func level_at(x: float) -> float:
	var bar := bar_rect()
	var index := floori((x - bar.position.x) / (SEG_W + SEG_GAP))
	return clampf(float(index + 1) / STEPS, 0.0, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed:
			if button.button_index == MOUSE_BUTTON_LEFT:
				_dragging = false
			return
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				grab_focus()
				var x := button.position.x
				if up_rect().has_point(Vector2(x, 1.0)):
					step(1)
				elif down_rect().has_point(Vector2(x, 1.0)):
					step(-1)
				elif x >= bar_rect().position.x - SEG_GAP and x <= bar_rect().end.x + SEG_GAP:
					_dragging = true
					set_level(level_at(x))
			MOUSE_BUTTON_WHEEL_UP:
				step(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				step(-1)
			_:
				return
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		set_level(level_at((event as InputEventMouseMotion).position.x))
		accept_event()


func _draw() -> void:
	var field := Rect2(Vector2.ZERO, size)
	var mid := field.get_center().y
	var state := "focus" if has_focus() else ("hover" if _hover else "normal")
	if not _plates.has(state):
		_plates[state] = PageShell.button_nine_patch(UiTokens.Hand.ROGUE, state)
	draw_style_box(_plates[state], field)
	if has_focus():
		draw_style_box(UiTokens.focus_ring(), field)
	elif _hover:
		draw_rect(field.grow(-4.0), Color(Palette.SAND, 0.65), false, 1.5)
	var ink := UiTokens.TEXT
	var font := UiFonts.bold()
	var baseline := mid + (font.get_ascent(UiTokens.LABEL) - font.get_descent(UiTokens.LABEL)) * 0.5
	draw_string(font, Vector2(PAD, baseline), words, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTokens.LABEL, ink)
	_draw_arrow(down_rect(), -1.0, ink if level > 0.0 else Color(ink, 0.3))
	_draw_arrow(up_rect(), 1.0, ink if level < 1.0 else Color(ink, 0.3))
	var bar := bar_rect()
	var filled := steps_filled()
	for i in STEPS:
		var h := 10.0 + 14.0 * float(i) / (STEPS - 1)
		var seg := Rect2(bar.position.x + i * (SEG_W + SEG_GAP), mid + 12.0 - h, SEG_W, h)
		if i < filled:
			draw_rect(seg, UiTokens.ACCENT if has_focus() else ink)
		else:
			draw_rect(seg, UiTokens.LINE, false, 2.0)


func _draw_arrow(rect: Rect2, direction: float, color: Color) -> void:
	var c := rect.get_center()
	var w := 7.0
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(direction * w, 0.0), c + Vector2(-direction * w, -w * 1.2), c + Vector2(-direction * w, w * 1.2)]), color)
