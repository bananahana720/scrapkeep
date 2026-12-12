extends CanvasLayer

const Palette := preload("res://src/core/palette.gd")

var _panel := PanelContainer.new()
var _title := Label.new()
var _line := Label.new()
var _queue: Array[Dictionary] = []
var _left := 0.0
var _tint: ColorRect


func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = not get_tree().paused
	_panel.name = "ColdOpen"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.offset_left = 28.0
	_panel.offset_right = 520.0
	_panel.offset_top = -268.0
	_panel.offset_bottom = -172.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Palette.CHARCOAL, 0.92)
	style.border_color = Palette.VERDIGRIS
	style.border_width_left = 5
	style.set_content_margin_all(10.0)
	style.content_margin_left = 16.0
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(box)
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Palette.AMBER)
	box.add_child(_title)
	_line.add_theme_font_size_override("font_size", 16)
	_line.add_theme_color_override("font_color", Palette.SAND)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_line)
	_panel.hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		hide()
	elif what == NOTIFICATION_UNPAUSED:
		show()


func enqueue(beat: Dictionary) -> void:
	_queue.append(beat)
	if _left <= 0.0:
		_advance()


func crossfade(fade: Dictionary) -> void:
	_tint = ColorRect.new()
	_tint.name = "GoldenDuskTint"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = fade["from_tint"]
	add_child(_tint)
	move_child(_tint, 0)
	var tween := _tint.create_tween()
	tween.tween_property(_tint, "color", fade["to_tint"], fade["seconds"]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_tint.queue_free)


func step(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_advance()
	else:
		_panel.modulate.a = minf(1.0, _left / 0.4)


func _advance() -> void:
	if _queue.is_empty():
		_left = 0.0
		_panel.hide()
		return
	var beat: Dictionary = _queue.pop_front()
	_title.text = beat.get("title", String(beat["speaker"]).to_upper())
	_line.text = "%s: %s" % [beat["speaker"], beat["line"]] if beat.has("title") else beat["line"]
	_left = beat["duration_s"]
	_panel.modulate.a = 1.0
	_panel.show()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or (InputMap.has_action("cl_jump") and event.is_action_pressed("cl_jump")):
		if is_instance_valid(_tint):
			_tint.queue_free()
		_advance()
