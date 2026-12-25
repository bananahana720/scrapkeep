extends SceneTree

const HoldToSkip := preload("res://src/ui/hold_to_skip.gd")
const T := preload("res://tests/support/t.gd")

# Leaving a scene takes one key held for a whole second, pressed while the scene is up: keyboard, mouse and pad alike.

var t := T.new("hold_to_skip_test")


func _initialize() -> void:
	for hz: int in [60, 90, 120]:
		for what in [_key(KEY_W), _button(MOUSE_BUTTON_LEFT), _pad(JOY_BUTTON_A)]:
			_whole_second(what, hz)
		_hammering(hz)
	_held_before()
	_two_at_once()
	_lost_window()
	_slow_frame()
	_wheel()
	quit(t.verdict())


func _whole_second(event: InputEvent, hz: int) -> void:
	var hold := HoldToSkip.new()
	hold.hear(event)
	var ticks := 0
	while not hold.step(1.0 / hz) and ticks < hz * 3:
		ticks += 1
	t.check("%s at %d Hz skips after one second" % [event.as_text(), hz], absf(float(ticks + 1) / hz - 1.0) <= 1.5 / hz, "%d ticks" % (ticks + 1))
	hold = HoldToSkip.new()
	hold.hear(event)
	var early := false
	for i in int(hz * 0.9):
		early = hold.step(1.0 / hz) or early
	t.check("%s at %d Hz shows how far it is" % [event.as_text(), hz], not early and absf(hold.share() - 0.9) < 0.03, "%.2f" % hold.share())
	hold.hear(_up(event))
	t.check("%s at %d Hz let go starts from nothing" % [event.as_text(), hz], not hold.step(0.5) and hold.share() == 0.0)


func _hammering(hz: int) -> void:
	var hold := HoldToSkip.new()
	var skipped := false
	for i in hz * 10:
		var event := _key([KEY_SPACE, KEY_W, KEY_E][(i / 8) % 3])
		if i % 8 == 0:
			hold.hear(event)
		elif i % 8 == 6:
			hold.hear(_up(event))
		skipped = hold.step(1.0 / hz) or skipped
	t.check("ten seconds of hammering at %d Hz skip nothing" % hz, not skipped)


# What was down before the scene sends only repeats, and at last a release.
func _held_before() -> void:
	var hold := HoldToSkip.new()
	var skipped := false
	for i in 300:
		var repeat := _key(KEY_W)
		repeat.echo = true
		hold.hear(repeat)
		skipped = hold.step(1.0 / 60.0) or skipped
	t.check("a key held since before the scene never counts, nor its repeat", not skipped and hold.share() == 0.0)
	hold.hear(_up(_key(KEY_W)))
	hold.hear(_key(KEY_W))
	t.check("let go and pressed again it does", not hold.step(0.05) and hold.share() > 0.0)


func _two_at_once() -> void:
	var hold := HoldToSkip.new()
	hold.hear(_key(KEY_W))
	for i in 30:
		hold.step(1.0 / 60.0)
	hold.hear(_key(KEY_E))
	hold.hear(_up(_key(KEY_W)))
	for i in 40:
		hold.step(1.0 / 60.0)
	t.check("the time of one key is not handed to the next", hold.share() < 0.7, "%.2f" % hold.share())


func _lost_window() -> void:
	var hold := HoldToSkip.new()
	hold.hear(_key(KEY_ALT))
	hold.step(0.1)
	hold.let_go()
	t.check("a key whose release was lost with the window is let go", hold.share() == 0.0)


func _slow_frame() -> void:
	var hold := HoldToSkip.new()
	hold.hear(_key(KEY_SPACE))
	t.check("a tap in a frame that took two seconds skips nothing", not hold.step(2.0))


func _wheel() -> void:
	var hold := HoldToSkip.new()
	hold.hear(_button(MOUSE_BUTTON_WHEEL_UP))
	for i in 120:
		hold.step(1.0 / 60.0)
	t.eq("the wheel holds nothing", hold.share(), 0.0)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _button(index: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	return event


func _pad(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func _up(event: InputEvent) -> InputEvent:
	var out := event.duplicate()
	out.pressed = false
	return out
