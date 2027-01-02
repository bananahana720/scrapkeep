extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")
const Bindings := preload("res://src/core/bindings.gd")

# A choice about the picture was made, or a row went back to how the game came: the game shows it at once.
signal changed(id: String)

const FILE := "settings.json"
const FULLSCREEN := "fullscreen"
const QUALITY := "quality"
const REDUCED_MOTION := "reduced_motion"
const REDUCE_FLASHES := "reduce_flashes"
const FRAME_SMOOTHING := "frame_smoothing"
const WIDE_PICTURE := "wide_picture"
const SHAKE := "shake"
const RUMBLE := "rumble"
const PUNCH := "punch"
const PUNCH_DEFAULT := 0.5
const PUNCH_LEVELS := [0.0, 0.5, 1.0]
const DEFAULTS := {
	"comfort": {
		PUNCH: PUNCH_DEFAULT,
	},
}
const HELPERS := {
	FRAME_SMOOTHING: "Smoother motion, about 11 ms added input lag",
	WIDE_PICTURE: "Fills ultrawide screens; off keeps black bars",
	COLOUR_HELP: "Danger turns violet, for red and green sight",
	TEXT_SIZE: "A page grows as far as it fits the screen",
}
const STICK_SENSITIVITY := "stick_sensitivity"
const INVERT_Y := "invert_y"
const MOUSE_INVERT_Y := "mouse_invert_y"
const STICK_DEADZONE := "stick_deadzone"
const MOUSE_SENSITIVITY := "mouse_sensitivity"
const AIM_ASSIST := "aim_assist"
# Degrees added to the height of the picture, frames a second (0: no limit), 1 waits for the screen.
const VIEW_ADD := "view_add"
const FRAME_LIMIT := "frame_limit"
const VSYNC := "vsync"
# How large the words stand, 1 as drawn. Colour help is 1 for on.
const TEXT_SIZE := "text_size"
const COLOUR_HELP := "colour_help"
const FLASHES := ["full", "softer", "least"]
const FLASH_LEVELS := [0.0, 0.5, 1.0]
const DISPLAY := {
	VIEW_ADD: {"plain": 0.0, "least": -10.0, "most": 15.0},
	FRAME_LIMIT: {"plain": 0.0, "least": 30.0, "most": 480.0},
	VSYNC: {"plain": 1.0, "least": 0.0, "most": 1.0},
	TEXT_SIZE: {"plain": 1.0, "least": 1.0, "most": 1.3},
	COLOUR_HELP: {"plain": 0.0, "least": 0.0, "most": 1.0},
}
const LOOK_DEFAULTS := {
	STICK_SENSITIVITY: 2.6,
	INVERT_Y: 0.0,
	MOUSE_INVERT_Y: 0.0,
	STICK_DEADZONE: 0.2,
	MOUSE_SENSITIVITY: 0.0022,
	AIM_ASSIST: 0.5,
}

const SHAPE := {
	"volumes": SafeStore.NUMBERS,
	"comfort": SafeStore.NUMBERS,
	"look": SafeStore.NUMBERS,
	"display": SafeStore.NUMBERS,
	"bindings": SafeStore.STRING_MAP,
}

var path := ""
var volumes := {}
var comfort := {}
var look := {}
var display := {}
var bindings := {}
var last_error := ""
var _save_blocked := false


func _init(storage_dir := "user://") -> void:
	path = storage_dir.path_join(FILE)
	load_saved()


func load_saved() -> void:
	volumes = {}
	comfort = {}
	look = {}
	display = {}
	bindings = {}
	var read := TypedJsonStore.load_or_recover_unversioned(path, SHAPE)
	_save_blocked = read.is_blocked()
	last_error = read.why
	if not read.is_ok():
		return
	var parsed: Dictionary = read.doc
	var saved: Dictionary = parsed.get("volumes", {})
	for bus in saved:
		volumes[String(bus)] = clampf(float(saved[bus]), 0.0, 1.0)
	var feel: Dictionary = parsed.get("comfort", {})
	for id in feel:
		comfort[String(id)] = clampf(float(feel[id]), 0.0, 1.0)
	var aiming: Dictionary = parsed.get("look", {})
	for id in aiming:
		look[String(id)] = _look_value(String(id), float(aiming[id]))
	var picture: Dictionary = parsed.get("display", {})
	for id: String in picture:
		display[id] = _display_value(id, float(picture[id]))
	var rebound: Dictionary = parsed.get("bindings", {})
	for action in rebound:
		bindings[String(action)] = String(rebound[action])


func set_volume(bus: String, level: float) -> void:
	volumes[bus] = clampf(level, 0.0, 1.0)
	save()


func set_comfort(id: String, level: float) -> void:
	comfort[id] = clampf(level, 0.0, 1.0)
	save()


func set_look(id: String, value: float) -> void:
	look[id] = _look_value(id, value)
	save()


func set_display(id: String, value: float) -> void:
	display[id] = _display_value(id, value)
	save()
	changed.emit(id)


func shown(id: String) -> float:
	return float(display.get(id, DISPLAY[id].plain))


# A limit of 0 is no limit; a value this build does not know stays as it is.
func _display_value(id: String, value: float) -> float:
	if not DISPLAY.has(id):
		return value
	var row: Dictionary = DISPLAY[id]
	return float(row.plain) if not is_finite(value) or value == float(row.plain) else clampf(value, row.least, row.most)


func stick_sensitivity() -> float:
	return float(look.get(STICK_SENSITIVITY, LOOK_DEFAULTS[STICK_SENSITIVITY]))


func invert_y() -> bool:
	return float(look.get(INVERT_Y, LOOK_DEFAULTS[INVERT_Y])) >= 0.5


func mouse_invert_y() -> bool:
	return float(look.get(MOUSE_INVERT_Y, LOOK_DEFAULTS[MOUSE_INVERT_Y])) >= 0.5


func stick_deadzone() -> float:
	return float(look.get(STICK_DEADZONE, LOOK_DEFAULTS[STICK_DEADZONE]))


func mouse_sensitivity() -> float:
	return float(look.get(MOUSE_SENSITIVITY, LOOK_DEFAULTS[MOUSE_SENSITIVITY]))


func aim_assist() -> float:
	return float(look.get(AIM_ASSIST, LOOK_DEFAULTS[AIM_ASSIST]))


func _look_value(id: String, value: float) -> float:
	if not is_finite(value):
		return float(LOOK_DEFAULTS.get(id, 0.0))
	if id == INVERT_Y or id == MOUSE_INVERT_Y or id == STICK_DEADZONE or id == AIM_ASSIST:
		return clampf(value, 0.0, 1.0)
	if id == STICK_SENSITIVITY or id == MOUSE_SENSITIVITY:
		return maxf(0.0, value)
	return value


func fullscreen() -> bool:
	return float(comfort.get(FULLSCREEN, 1.0)) >= 0.5


func reduced_motion() -> bool:
	return float(comfort.get(REDUCED_MOTION, 0.0)) >= 0.5


func reduce_flashes() -> bool:
	return float(comfort.get(REDUCE_FLASHES, 0.0)) >= 0.5


# 0 full, 1 softer, 2 least. A build from before the middle step reads it as fewer flashes.
func flash_step() -> int:
	var level := float(comfort.get(REDUCE_FLASHES, 0.0))
	return 0 if level < 0.5 else (1 if level < 0.75 else 2)


func frame_smoothing() -> bool:
	return float(comfort.get(FRAME_SMOOTHING, 1.0)) >= 0.5


func wide_picture() -> bool:
	return float(comfort.get(WIDE_PICTURE, 1.0)) >= 0.5


func quality() -> int:
	return 1 if float(comfort.get(QUALITY, 0.0)) >= 0.5 else 0


# A file from before rumble had a row of its own: the pad shook as much as the screen did.
func rumble_level() -> float:
	return clampf(float(comfort.get(RUMBLE, comfort.get(SHAKE, 1.0))), 0.0, 1.0)


func punch_level() -> float:
	return clampf(float(comfort.get(PUNCH, DEFAULTS["comfort"][PUNCH])), 0.0, 1.0)


static func punch_mode_of(level: float) -> String:
	if level < 0.25:
		return "comic"
	if level > 0.75:
		return "overdrive"
	return "snap"


func punch_mode() -> String:
	return punch_mode_of(punch_level())


func binding(action: String) -> String:
	return String(bindings.get(action, ""))


func binding_events(action: String) -> Array:
	if not Bindings.actions().has(action):
		return []
	return Bindings.decode(binding(action))


func set_binding(action: String, events: Array) -> void:
	if Bindings.actions().get(action, {}).get("motion", false):
		return
	var text := Bindings.encode(events)
	if text.is_empty():
		clear_binding(action)
		return
	bindings[action] = text
	save()


func merge_binding(action: String, events: Array) -> void:
	var kept := []
	for old in binding_events(action):
		var replaced := false
		for event in events:
			replaced = replaced or Bindings.kind_of(old) == Bindings.kind_of(event)
		if not replaced:
			kept.append(old)
	kept.append_array(events)
	set_binding(action, kept)


func clear_binding(action: String) -> void:
	bindings.erase(action)
	save()


# Back to how the game came, in one write.
func forget(comfort_ids: Array, look_ids: Array, buses: Array, display_ids := []) -> void:
	_drop(comfort, comfort_ids)
	_drop(look, look_ids)
	_drop(volumes, buses)
	_drop(display, display_ids)
	save()
	for id: String in comfort_ids + look_ids + display_ids:
		changed.emit(id)


func _drop(from: Dictionary, ids: Array) -> void:
	for id: String in ids:
		var _was_set := from.erase(id)


func save() -> void:
	if _save_blocked:
		return
	var data := {"volumes": volumes, "comfort": comfort}
	if not look.is_empty():
		data["look"] = look
	if not display.is_empty():
		data["display"] = display
	if not bindings.is_empty():
		data["bindings"] = bindings
	var err := TypedJsonStore.write_document(path, data, "  ", false, false, true)
	last_error = "" if err == OK else error_string(err)


# How large the words stand now: the player's size, or less while a page would not fit at it.
static func hold_text_size(window: Window, wish: float, most: float) -> void:
	window.content_scale_factor = clampf(minf(wish, most), 1.0, float(DISPLAY[TEXT_SIZE].most))
