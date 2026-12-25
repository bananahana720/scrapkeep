extends SceneTree

# A key the game draws is the key that does it: at the start, with every key moved to another action, on a pad and on a
# rebound pad. The key is read back from its picture and the action map is asked what that press does.

const T := preload("res://tests/support/t.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const ClassKit := preload("res://src/ui/class_kit.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const ControlsDiagram := preload("res://src/ui/controls_diagram.gd")

# What a sign asks for and the action that does it.
const SIGNS := {
	"interact": "cl_interact", "jump": "cl_jump", "harpoon": "cl_harpoon", "winch": "cl_winch", "boost": "cl_boost",
	"ultimate": "cl_ultimate", "fire": "cl_fire", "letgo": "cl_harpoon", "pull": "cl_harpoon", "recall": "cl_ultimate",
	"bail": "cl_jump",
}
# The verbs other places draw by name: the slam, the pilot's own move, the HUD and the diagrams.
const VERBS := {
	"haul": "cl_haul", "harpoon": "cl_harpoon", "boost": "cl_boost", "jump": "cl_jump", "fire": "cl_fire",
	"interact": "cl_interact", "active": "cl_active", "ultimate": "cl_ultimate", "winch": "cl_winch",
}
const PAD_IDS := {
	"pad_a": JOY_BUTTON_A, "pad_b": JOY_BUTTON_B, "pad_x": JOY_BUTTON_X, "pad_y": JOY_BUTTON_Y,
	"pad_lb": JOY_BUTTON_LEFT_SHOULDER, "pad_rb": JOY_BUTTON_RIGHT_SHOULDER, "key_l3": JOY_BUTTON_LEFT_STICK,
	"key_r3": JOY_BUTTON_RIGHT_STICK, "pad_back": JOY_BUTTON_BACK, "pad_start": JOY_BUTTON_START,
	"pad_dl": JOY_BUTTON_DPAD_LEFT, "pad_du": JOY_BUTTON_DPAD_UP, "pad_dr": JOY_BUTTON_DPAD_RIGHT,
	"pad_dd": JOY_BUTTON_DPAD_DOWN, "pad_p1": JOY_BUTTON_PADDLE1, "pad_p2": JOY_BUTTON_PADDLE2,
}
const PAD_AXES := {"pad_lt": JOY_AXIS_TRIGGER_LEFT, "pad_rt": JOY_AXIS_TRIGGER_RIGHT}
const MOUSE_IDS := {
	"key_lmb": MOUSE_BUTTON_LEFT, "key_rmb": MOUSE_BUTTON_RIGHT, "key_mmb": MOUSE_BUTTON_MIDDLE,
	"key_mb4": MOUSE_BUTTON_XBUTTON1, "key_mb5": MOUSE_BUTTON_XBUTTON2,
}

var t := T.new("key_truth_test")


func _initialize() -> void:
	Bindings.register_actions()
	Glyphs.reset_for_tests()
	_every_place("as shipped")
	_move_round(false)
	_every_place("keys moved")
	Glyphs.device = "pad"
	_every_place("pad as shipped")
	_move_round(true)
	_every_place("pad moved")
	quit(t.verdict())


# Every action takes the key, or the pad button, of the next one.
func _move_round(pad: bool) -> void:
	var actions: Array = VERBS.values()
	var held := []
	for action: String in actions:
		var mine := InputMap.action_get_events(action).filter(func(e: InputEvent): return _is_pad(e) == pad)
		held.append(mine)
		for event: InputEvent in mine:
			InputMap.action_erase_event(action, event)
	for i in actions.size():
		for event: InputEvent in held[(i + 1) % actions.size()]:
			InputMap.action_add_event(actions[i], event)


func _is_pad(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


func _press(id: String) -> InputEvent:
	if PAD_IDS.has(id):
		var button := InputEventJoypadButton.new()
		button.button_index = PAD_IDS[id]
		button.pressed = true
		return button
	if PAD_AXES.has(id):
		var motion := InputEventJoypadMotion.new()
		motion.axis = PAD_AXES[id]
		motion.axis_value = 1.0
		return motion
	if MOUSE_IDS.has(id):
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_IDS[id]
		click.pressed = true
		return click
	var key := InputEventKey.new()
	key.physical_keycode = OS.find_keycode_from_string(id.trim_prefix("key_").replace("_", " "))
	key.pressed = true
	return key


func _does(id: String, action: String) -> bool:
	return id != "" and InputMap.event_is_action(_press(id), action)


# `wrong` collects what was drawn for each thing that another press does.
func _ask(wrong: PackedStringArray, what: String, id: String, action: String) -> void:
	if not _does(id, action):
		wrong.append("%s draws %s, not a press of %s" % [what, id if id != "" else "nothing", action])


func _every_place(how: String) -> void:
	var wrong := PackedStringArray()
	for verb: String in SIGNS:
		_ask(wrong, "the %s sign" % verb, KeyGlyphs.glyph_of(verb), SIGNS[verb])
	for verb: String in VERBS:
		_ask(wrong, verb, Glyphs.of(verb), VERBS[verb])
		_ask(wrong, "a lesson for %s" % verb, Glyphs.of_step(VERBS[verb]), VERBS[verb])
	t.check("%s: every sign, lesson and verb" % how, wrong.is_empty(), "; ".join(wrong))
	wrong = PackedStringArray()
	var slams := 0
	for def in ClassDef.all():
		for record: Dictionary in ClassKit.card_keys(def):
			if record["slot"] == "smash":
				slams += 1
			var action: String = "cl_haul" if record["slot"] == "smash" else record["action"]
			_ask(wrong, "%s's card, %s" % [def.display_name, record["words"]], record["key"], action)
		# The keyboard picture stays a keyboard with a pad in use.
		var drawn := ControlsDiagram.entries(def)
		var on_keys := Glyphs.device
		Glyphs.device = "kbm"
		for record: Dictionary in ClassKit.keys(def):
			var caps := drawn.keys().filter(func(cap: String): return record["words"] in [drawn[cap]["label"], drawn[cap]["extra"]])
			if caps.is_empty():
				wrong.append("%s's keyboard picture lost %s" % [def.display_name, record["words"]])
			elif not caps.any(func(cap: String): return _does(cap, record["action"])):
				wrong.append("%s's keyboard picture puts %s on %s" % [def.display_name, record["words"], caps])
		Glyphs.device = on_keys
	t.check("%s: every pilot's card and keyboard picture" % how, slams > 0 and wrong.is_empty(), "; ".join(wrong))
