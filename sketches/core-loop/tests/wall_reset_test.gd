extends SceneTree

# A stage reset puts every cracked wall back, whatever it is built from.
# 1. The Dam's bulkhead: broken, its wreck stands; after a reset the wreck is hidden, still there, and
#    shows again at the next break. A plain wall behind it in the list comes back too.
# 2. The Sinkhole's crust wall: broken, its rubble lies there; after a reset it is gone.
# Both twice over, with no engine error. Planted: rubble that bears the wreck's own name takes the
# wreck with it.

const T := preload("res://tests/support/t.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")

const CRUISE := 14.0
const GRAVITY := 26.0
const RAM_SPEED := 26.0
const PLAIN := "plain_wall"
const ROUNDS := 2

var _t := T.new("wall_reset_test")
var _errors := ErrorLog.new()


class ErrorLog extends Logger:
	var seen: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			seen.append("%s:%d %s %s" % [file, line, code, rationale])


class FakeKit extends RefCounted:
	var sprinting := false
	var hooked := false
	var winching := false
	var anchor_body: Node3D = null


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	_check_bulkhead()
	_check_crust()
	_check_plant()
	OS.remove_logger(_errors)
	quit(_t.verdict())


## The park's own row `id` alone, with a plain wall behind it in the list.
func _built(park: String, id: String) -> Contraptions:
	var map := ParkMap.new("res://src/world/park/%s.json" % park)
	map.contraptions = map.contraptions.filter(func(spec: Dictionary) -> bool: return spec["id"] == id)
	map.contraptions.append({"id": PLAIN, "kind": "cracked_wall", "at": Vector2(300.0, 0.0),
		"size": Vector3(10.0, 6.0, 1.4), "turn": 0.0, "finish": "bore"})
	var devices := Contraptions.new()
	root.add_child(devices)
	devices.setup(map, func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z), CRUISE, GRAVITY)
	_t.eq("%s: both walls are built" % id, devices.walls.map(func(w: Dictionary) -> String: return w["spec"]["id"]), [id, PLAIN])
	return devices


func _ram(devices: Contraptions, wall: Dictionary) -> void:
	var body: Node3D = wall["body"]
	var along := body.global_basis.z
	devices.step(1.0 / 60.0, body.global_position + along * 2.0, -along * RAM_SPEED, FakeKit.new(), false)


func _stands(wall: Dictionary) -> bool:
	var body: Node3D = wall["body"]
	return not wall["broken"] and body.visible and body.position.is_equal_approx(wall["home"])


## Breaks both walls and resets, `ROUNDS` times. `broken` and `whole` look at the first wall in each state.
func _rounds(devices: Contraptions, id: String, broken: Callable, whole: Callable) -> void:
	var first: Dictionary = devices.walls[0]
	var plain: Dictionary = devices.walls[1]
	for n in ROUNDS:
		_ram(devices, first)
		_ram(devices, plain)
		_t.check("%s, round %d: both walls break" % [id, n], first["broken"] and plain["broken"])
		broken.call("%s, round %d" % [id, n])
		_errors.seen.clear()
		devices.reset()
		_t.eq("%s, round %d: the reset raises no engine error" % [id, n], _errors.seen, [] as Array[String])
		_t.check("%s, round %d: it stands again" % [id, n], _stands(first))
		_t.check("%s, round %d: the wall behind it stands again" % [id, n], _stands(plain))
		whole.call("%s, round %d" % [id, n])


func _check_bulkhead() -> void:
	var devices := _built("park_dam", "slot_bulkhead")
	var wall: Dictionary = devices.walls[0]
	_t.check("slot_bulkhead: its wreck is there after the build", is_instance_valid(wall.get("wreck")))
	_rounds(devices, "slot_bulkhead",
		func(label: String) -> void: _t.check(label + ": the wreck shows", is_instance_valid(wall["wreck"]) and wall["wreck"].visible),
		func(label: String) -> void: _t.check(label + ": the wreck is kept, hidden", is_instance_valid(wall["wreck"]) and not wall["wreck"].visible))
	devices.free()


func _check_crust() -> void:
	var devices := _built("park_sinkhole", "sealed_crosscut")
	var rubble := func() -> int: return devices.find_children("sealed_crosscut_*", "Node3D", false, false).filter(
		func(node: Node) -> bool: return node.find_child("Plate_1", true, false) != null).size()
	_t.eq("sealed_crosscut: no rubble after the build", rubble.call(), 0)
	_rounds(devices, "sealed_crosscut",
		func(label: String) -> void: _t.eq(label + ": its rubble lies there", rubble.call(), 1),
		func(label: String) -> void: _t.eq(label + ": its rubble is gone", rubble.call(), 0))
	devices.free()


func _check_plant() -> void:
	var devices := _built("park_dam", "slot_bulkhead")
	var wall: Dictionary = devices.walls[0]
	if is_instance_valid(wall.get("wreck")):
		(wall["wreck"] as Node3D).name = "slot_bulkhead" + SmashKits.RUBBLE
		_errors.seen.clear()
		devices.reset()
		_t.check("planted: a wreck named as rubble is lost, and the log shows it",
			not is_instance_valid(wall["wreck"]) and not _errors.seen.is_empty(), str(_errors.seen))
	devices.free()
