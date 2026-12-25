extends RefCounted

# Leaving a scene takes one key, button or pad button held for a whole second, pressed while the scene is up. A key that
# was down before sends no press here, only its repeats, and those never count.

const SECONDS := 1.0
# A frame that took longer than this was the scene loading, not somebody holding on.
const LONGEST_STEP := 0.1
const WHEEL := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]

# What is held, and for how long.
var _held := {}


func hear(event: InputEvent) -> void:
	var what := _what(event)
	if what == "" or event.is_echo():
		return
	if not event.is_pressed():
		_held.erase(what)
	elif not _held.has(what):
		_held[what] = 0.0


# True once something has been held long enough.
func step(delta: float) -> bool:
	for what in _held:
		_held[what] += minf(delta, LONGEST_STEP)
	return share() >= 1.0


# How much of the second the longest held one has behind it, 0 to 1.
func share() -> float:
	return clampf(_held.values().max() / SECONDS, 0.0, 1.0) if not _held.is_empty() else 0.0


# The window lost the keyboard: a release would not be heard.
func let_go() -> void:
	_held.clear()


static func _what(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key %d" % (event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	if event is InputEventMouseButton and not event.button_index in WHEEL:
		return "mouse %d" % event.button_index
	if event is InputEventJoypadButton:
		return "pad %d %d" % [event.device, event.button_index]
	if event is InputEventAction:
		return "action %s" % event.action
	return ""
