extends RefCounted

# The values the sandbox can change: how each is read, set and handed back. Movement values live in the game's tuning. The spawn director is made anew for every stage, so its values are kept here.

const Tuning := preload("res://src/movement/tuning.gd")

const TUNE := "tune"
const CAMERA := "camera"
const FEEL := "feel"
const DIRECTOR := "director"
# The movement's own sheets of values, where the game has them. Each gives a live copy; the file it ships stays as it is.
const SHEETS := {FEEL: "res://src/movement/feel_tuning.gd", CAMERA: "res://src/movement/camera_tuning.gd"}
const NEAR_CAP := "near_cap"
const MOVEMENT := {
	"drive_accel": "Push", "cruise": "Rolling speed", "air_control": "Steering in the air", "gravity": "Gravity",
	"jump_speed": "Jump", "restitution": "Bounce", "rolling_resistance": "Rolling drag", "slam_speed": "Slam speed",
	"dash_impulse": "Dash speed, at least", "harpoon_smash_speed": "Harpoon smash speed", "harpoon_lock_deg": "Harpoon aim help",
	"harpoon_rewind": "Harpoon rewind time", "rope_range": "Rope reach", "rope_spring": "Rope spring",
	"reel_force": "Winch pull", "reel_speed": "Winch speed", "slingshot_keep": "Speed kept on release",
	"slingshot_boost": "Speed added on release"}
const CAMERA_LABELS := {
	"rest_arm": "Distance at rest", "roll_arm": "Distance while rolling", "fov_rest": "View width at rest", "fov_fast": "View width at speed",
	"look_ahead_m": "Look ahead", "roll_lead_m": "Look ahead while rolling", "roll_follow": "How closely it follows",
	"fight_view": "Camera follows the fight", "fight_out_m": "Farther back in a fight", "fight_lift": "Higher up in a fight",
	"shoot_side_m": "Beside the ball while shooting", "shoot_up_m": "Higher while shooting", "shoot_meet_m": "Crosshair in the middle at"}
const FEEL_LABELS := {
	"coyote_time": "Late jump still counts, s", "jump_buffer": "Early jump waits, s", "boost_buffer": "Early boost waits, s",
	"action_buffer_s": "Other early keys wait, s", "slam_buffer_s": "Early slam waits, s", "empty_throw_s": "Missed hook is back after, s",
	"hook_tap_s": "Short hook press, s", "boost_impulse": "Boost speed", "boost_cooldown": "Time between boosts, s",
	"boost_by_key": "Boost goes where the keys point", "brake_resistance": "Brake", "brake_turn_boost": "Sharper turn while braking",
	"steer_full_at": "Diagonal turn is back at, times cruise", "steer_gain": "Diagonal turn", "steer_follow": "Turn follows a sprint",
	"stick_accel": "Hold on the ground", "stick_speed": "Holds fully up to speed", "quad_drag": "Air drag"}
const SHEET_LABELS := {FEEL: FEEL_LABELS, CAMERA: CAMERA_LABELS}
const DIRECTOR_SPECS := [
	{"key": "interval_scale", "label": "Time between groups, times", "min": 0.2, "max": 3.0, "step": 0.05, "value": 1.0},
	{"key": "pack_scale", "label": "Enemies at once, times", "min": 0.2, "max": 3.0, "step": 0.05, "value": 1.0},
	{"key": "elite_rate", "label": "More elite groups, times", "min": 0.0, "max": 10.0, "step": 0.5, "value": 1.0},
	{"key": NEAR_CAP, "label": "Close fighters, at most", "min": 1.0, "max": 48.0, "step": 1.0, "value": 24.0},
]

var rows := {}
var _game
var _director := {}
var _sheets := {}


func setup(game) -> void:
	_game = game
	for spec in Tuning.SPECS:
		_add(spec, TUNE, MOVEMENT.get(spec["key"], spec["label"]), game.tuning.base(spec["key"]))
	for head in SHEETS:
		if ResourceLoader.exists(SHEETS[head]):
			add_sheet(head, load(SHEETS[head]).live())
	for spec in DIRECTOR_SPECS:
		_add(spec, DIRECTOR, spec["label"], spec["value"])
	rows[NEAR_CAP]["was"] = float(game.world.director.NEAR_FIGHTER_CAP)


# Each value brings its own range: "min, max, step".
func add_sheet(head: String, sheet: Resource) -> void:
	_sheets[head] = sheet
	var labels: Dictionary = SHEET_LABELS[head]
	for row in sheet.get_property_list():
		if labels.has(row["name"]):
			var span: PackedFloat64Array = row["hint_string"].split_floats(",")
			_add({"key": row["name"], "min": span[0], "max": span[1], "step": span[2]}, head, labels[row["name"]], sheet.get(row["name"]))


func _add(spec: Dictionary, head: String, label: String, was: float) -> void:
	rows[spec["key"]] = {"head": head, "label": label, "min": spec["min"], "max": spec["max"], "step": spec["step"], "was": was}


func keys_of(head: String) -> Array:
	return MOVEMENT.keys() if head == TUNE else rows.keys().filter(func(key: String) -> bool: return rows[key].head == head)


func read(key: String) -> float:
	match rows[key].head:
		TUNE:
			return _game.tuning.base(key)
		CAMERA, FEEL:
			return _sheets[rows[key].head].get(key)
	return _director.get(key, rows[key].was)


func write(key: String, value: float) -> void:
	var row: Dictionary = rows[key]
	value = clampf(value, row.min, row.max)
	match row.head:
		TUNE:
			_game.tuning.set_value(key, value)
		CAMERA, FEEL:
			_sheets[row.head].set(key, value)
		DIRECTOR:
			_director[key] = value
			_push(key)


func nudge(key: String, steps: int) -> void:
	write(key, snappedf(read(key) + steps * rows[key].step, 0.0001))


func changed(key: String) -> bool:
	return not is_equal_approx(read(key), rows[key].was)


func all_changed() -> Array:
	return rows.keys().filter(changed)


func reset(key: String) -> void:
	write(key, rows[key].was)
	_director.erase(key)


# A new stage has a new director.
func push_director() -> void:
	for key in _director:
		_push(key)


func _push(key: String) -> void:
	var director = _game.world.director
	if key == NEAR_CAP:
		director.near_fighter_cap = int(_director[key])
	else:
		director.set_dev_scale(key, _director[key])


func command(key: String) -> String:
	return "%s %s %s" % [rows[key].head, key, text_of(read(key))]


func summary() -> String:
	var lines := PackedStringArray()
	for key in all_changed():
		lines.append("%s = %s (was %s)" % [key, text_of(read(key)), text_of(rows[key].was)])
	for key in all_changed():
		lines.append(command(key))
	return "\n".join(lines)


static func text_of(value: float) -> String:
	return str(int(value)) if value == floorf(value) else ("%.4f" % value).rstrip("0")
