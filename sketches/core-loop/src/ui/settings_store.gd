extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")
const Bindings := preload("res://src/core/bindings.gd")

const FILE := "settings.json"
const FULLSCREEN := "fullscreen"
const QUALITY := "quality"
const REDUCED_MOTION := "reduced_motion"
const REDUCE_FLASHES := "reduce_flashes"
const FRAME_SMOOTHING := "frame_smoothing"
const WIDE_PICTURE := "wide_picture"
const PUNCH := "punch"
const PUNCH_DEFAULT := 0.5
const PUNCH_LEVELS := [0.0, 0.5, 1.0]
const CAMERA_LOOK := "camera_look"
const CAMERA_LOOK_MODES := ["standard", "clean", "dreamscape", "field_tape", "film_16mm"]
const CAMERA_LOOK_LEVELS := [0.0, 0.25, 0.5, 0.75, 1.0]
const CAMERA_LOOK_DEFAULT := 0.0
const DEFAULTS := {
	"comfort": {
		PUNCH: PUNCH_DEFAULT,
		CAMERA_LOOK: CAMERA_LOOK_DEFAULT,
	},
}
const HELPERS := {
	FRAME_SMOOTHING: "Smoother motion, about 11 ms added input lag",
	WIDE_PICTURE: "Fills ultrawide screens; off keeps black bars",
	CAMERA_LOOK: "Subtle lens finish or stylized camera filters",
}
const STICK_SENSITIVITY := "stick_sensitivity"
const INVERT_Y := "invert_y"
const STICK_DEADZONE := "stick_deadzone"
const MOUSE_SENSITIVITY := "mouse_sensitivity"
const AIM_ASSIST := "aim_assist"
const LOOK_DEFAULTS := {
	STICK_SENSITIVITY: 2.6,
	INVERT_Y: 0.0,
	STICK_DEADZONE: 0.2,
	MOUSE_SENSITIVITY: 0.0022,
	AIM_ASSIST: 0.5,
}

var path := ""
var volumes := {}
var comfort := {}
var look := {}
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
	bindings = {}
	var read := SafeStore.load_or_quarantine(path, {"volumes": SafeStore.NUMBERS, "comfort": SafeStore.NUMBERS, "look": SafeStore.NUMBERS, "bindings": SafeStore.STRING_MAP})
	_save_blocked = read.state == "blocked"
	last_error = read.get("why", "")
	if read.state != "ok":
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


func stick_sensitivity() -> float:
	return float(look.get(STICK_SENSITIVITY, LOOK_DEFAULTS[STICK_SENSITIVITY]))


func invert_y() -> bool:
	return float(look.get(INVERT_Y, LOOK_DEFAULTS[INVERT_Y])) >= 0.5


func stick_deadzone() -> float:
	return float(look.get(STICK_DEADZONE, LOOK_DEFAULTS[STICK_DEADZONE]))


func mouse_sensitivity() -> float:
	return float(look.get(MOUSE_SENSITIVITY, LOOK_DEFAULTS[MOUSE_SENSITIVITY]))


func aim_assist() -> float:
	return float(look.get(AIM_ASSIST, LOOK_DEFAULTS[AIM_ASSIST]))


func _look_value(id: String, value: float) -> float:
	if not is_finite(value):
		return float(LOOK_DEFAULTS.get(id, 0.0))
	if id == INVERT_Y or id == STICK_DEADZONE or id == AIM_ASSIST:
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


func frame_smoothing() -> bool:
	return float(comfort.get(FRAME_SMOOTHING, 1.0)) >= 0.5


func wide_picture() -> bool:
	return float(comfort.get(WIDE_PICTURE, 1.0)) >= 0.5


func quality() -> int:
	return 1 if float(comfort.get(QUALITY, 0.0)) >= 0.5 else 0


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


func camera_look_level() -> float:
	return clampf(float(comfort.get(CAMERA_LOOK, DEFAULTS["comfort"][CAMERA_LOOK])), 0.0, 1.0)


static func camera_look_mode_of(level: float) -> String:
	var clamped := clampf(level, 0.0, 1.0)
	var best := 0
	for i in CAMERA_LOOK_LEVELS.size():
		if absf(float(CAMERA_LOOK_LEVELS[i]) - clamped) < absf(float(CAMERA_LOOK_LEVELS[best]) - clamped):
			best = i
	return String(CAMERA_LOOK_MODES[best])


static func camera_look_level_of(mode_id: String) -> float:
	var idx := CAMERA_LOOK_MODES.find(mode_id)
	return float(CAMERA_LOOK_LEVELS[idx]) if idx >= 0 else CAMERA_LOOK_DEFAULT


func camera_look() -> String:
	return camera_look_mode_of(camera_look_level())


func set_camera_look(mode_id: String) -> void:
	set_comfort(CAMERA_LOOK, camera_look_level_of(mode_id))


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


func save() -> void:
	if _save_blocked:
		return
	var data := {"volumes": volumes, "comfort": comfort}
	if not look.is_empty():
		data["look"] = look
	if not bindings.is_empty():
		data["bindings"] = bindings
	var err := SafeStore.write_kept(path, JSON.stringify(data, "  "))
	last_error = "" if err == OK else error_string(err)
