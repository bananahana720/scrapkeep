extends CanvasLayer

# One evening colour over the whole picture that fades by itself, for the launch from the isle to the
# spire (stage_beats.gd LAUNCH_CROSSFADE). Jump or a menu key takes it off at once.

var _tint := ColorRect.new()


func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_tint.name = "GoldenDuskTint"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tint)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		visible = what == NOTIFICATION_UNPAUSED


func run(fade: Dictionary) -> void:
	_tint.color = fade["from_tint"]
	var tween := create_tween()
	tween.tween_property(_tint, "color", fade["to_tint"], fade["seconds"]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_tint.hide)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or (InputMap.has_action("cl_jump") and event.is_action_pressed("cl_jump")):
		_tint.hide()
