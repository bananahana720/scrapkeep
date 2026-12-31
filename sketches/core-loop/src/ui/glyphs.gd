extends RefCounted

const Bindings := preload("res://src/core/bindings.gd")


# Everything that draws a key and has to hear, by sync_glyphs(), that the player changed device.
const GROUP := &"key_caps"

static var device := "kbm"

# What each action's key was last read as: [device, events, id]. A rebinding puts other events in the
# InputMap, so the same events on the same device always read the same.
static var _read := {}

const PAD_BUTTONS := {
	JOY_BUTTON_A: "pad_a", JOY_BUTTON_B: "pad_b", JOY_BUTTON_X: "pad_x", JOY_BUTTON_Y: "pad_y",
	JOY_BUTTON_LEFT_SHOULDER: "pad_lb", JOY_BUTTON_RIGHT_SHOULDER: "pad_rb", JOY_BUTTON_START: "pad_start",
	JOY_BUTTON_BACK: "pad_back", JOY_BUTTON_LEFT_STICK: "key_l3", JOY_BUTTON_RIGHT_STICK: "key_r3",
	JOY_BUTTON_DPAD_LEFT: "pad_dl", JOY_BUTTON_DPAD_UP: "pad_du", JOY_BUTTON_DPAD_RIGHT: "pad_dr",
	JOY_BUTTON_DPAD_DOWN: "pad_dd",
	JOY_BUTTON_MISC1: "pad_misc", JOY_BUTTON_PADDLE1: "pad_p1", JOY_BUTTON_PADDLE2: "pad_p2",
	JOY_BUTTON_PADDLE3: "pad_p3", JOY_BUTTON_PADDLE4: "pad_p4", JOY_BUTTON_TOUCHPAD: "pad_touch",
}
const PAD_TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: "pad_lt", JOY_AXIS_TRIGGER_RIGHT: "pad_rt"}
const PAD_STICKS := {"roll": "pad_ls", "look": "pad_rs"}


static func reset_for_tests() -> void:
	device = "kbm"
	_read.clear()


static func is_pad() -> bool:
	return device == "pad"


static func consumable() -> String:
	return of_action(Bindings.CONSUMABLE_ACTION, PAD_BUTTONS.get(Bindings.CONSUMABLE_PAD, "key_l3") if is_pad() else "key_c")


static func notes() -> String:
	return "pad_back" if is_pad() else "key_tab"


static func of(verb: String) -> String:
	if not Bindings.VERBS.has(verb):
		return ""
	var table: String = Bindings.glyph(verb)
	if PAD_STICKS.has(verb):
		return PAD_STICKS[verb] if is_pad() else table
	var actions: Dictionary = Bindings.VERBS[verb]["actions"]
	return of_action(actions.keys()[0], table)


# The keys of a move in the order they are pressed: verbs, or single actions (craft_turns.gd "press").
static func of_press(press: Array) -> Array[String]:
	var out: Array[String] = []
	for name: String in press:
		out.append(of_step(name))
	return out


static func of_step(name: String) -> String:
	var number := name.get_slice("_", 2)
	return of(name) if Bindings.VERBS.has(name) else of_action(name, "key_" + number if number != "" else "key_bind")


static func of_action(action: String, fallback: String) -> String:
	if not InputMap.has_action(action):
		return fallback
	var events := InputMap.action_get_events(action)
	var read: Array = _read.get(action, [])
	if read.is_empty() or read[0] != device or read[1] != events:
		read = [device, events, _id_among(events)]
		_read[action] = read
	return read[2] if read[2] != "" else fallback


static func _id_among(events: Array[InputEvent]) -> String:
	var saw_device := false
	for event in events:
		if is_pad():
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				saw_device = true
			var pid := _pad_id(event)
			if pid != "":
				return pid
		else:
			if event is InputEventKey or event is InputEventMouseButton:
				saw_device = true
			var did := _desk_id(event)
			if did != "":
				return did
	if saw_device:
		return "pad_btn" if is_pad() else "key_bind"
	return ""


static func _pad_id(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return PAD_BUTTONS.get(event.button_index, "pad_b%d" % event.button_index if event.button_index >= 0 else "")
	if event is InputEventJoypadMotion:
		return PAD_TRIGGERS.get(event.axis, "")
	return ""


static func _desk_id(event: InputEvent) -> String:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_NONE:
			return ""
		return "key_" + OS.get_keycode_string(code).to_lower().replace(" ", "_")
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			return "key_lmb"
		if event.button_index == MOUSE_BUTTON_RIGHT:
			return "key_rmb"
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			return "key_mmb"
		if event.button_index == MOUSE_BUTTON_XBUTTON1:
			return "key_mb4"
		if event.button_index == MOUSE_BUTTON_XBUTTON2:
			return "key_mb5"
		if event.button_index > 0:
			return "key_m%d" % event.button_index
	return ""
