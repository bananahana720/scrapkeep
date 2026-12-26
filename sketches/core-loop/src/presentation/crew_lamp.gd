extends Node3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const CrewLampField := preload("res://src/presentation/crew_lamp_field.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")


const ROWS := {
	"mag_trapper": {"part": "MagTrapperBody/Cart", "at": Vector3(0.0, 1.41, 0.15)},
	"hooker": {"part": "HookerBody/Body", "at": Vector3(0.0, 1.41, 0.2)},
	"jolt_layer": {"part": "JoltBody", "at": Vector3(0.0, 1.11, 0.32)},
	"catch_trap": {"part": "CatchBody", "at": Vector3(0.0, 0.83, 0.45)},
	"plated_brute": {"part": "BruteBody", "at": Vector3(0.0, 1.23, 0.23)},
	"ramp_flipper": {"part": "RampBody", "at": Vector3(0.0, 1.25, 0.17)},
	"bola_thrower": {"part": "BolaThrowerBody", "at": Vector3(0.0, 1.13, 0.29)},
	"netcaster": {"part": "NetcasterBody/Body", "at": Vector3(0.0, 1.1, 0.38)},
	"deflector": {"part": "DeflectorBody/Body", "at": Vector3(0.0, 1.22, 0.33)},
	"gyro_jammer": {"part": "GyroBody", "at": Vector3(0.0, 1.02, 0.26)},
	"swatter": {"part": "SwatterBody", "at": Vector3(0.0, 1.2, 0.18)},
	"anchor_crew": {"part": "AnchorCrewBody", "at": Vector3(0.0, 1.46, 0.39)},
	"winch_drone": {"part": "WinchBody/Body", "at": Vector3(0.0, 0.95, 0.39)},
}

# The big lamp of a machine that waits in one place, before its head: how far ahead of that, how high over it, and how
# many times as large as the small ones. It has to be read from forty metres.
const BIG := {
	"lobber": {"ahead": 0.55, "up": 0.0, "size": 4.6},
	"dispatcher": {"ahead": 0.75, "up": 0.0, "size": 4.6},
	"foreman": {"ahead": 0.55, "up": 0.0, "size": 4.6},
}
# Half asleep it is a slit that breathes. Awake it is round, steady and bright.
const SLIT := 0.26
const OPENS_S := 0.22
const BREATH_S := 2.6
const BREATH := Vector2(0.35, 0.8)
const RIM := 0.16
const HEAD := "Look"

const SWELL := 2.6
const REST := 0.25
const PEAK := CrewLampField.PEAK
const REST_TINT := 0.45
const FADE := 0.3
const PANIC_HZ := 8.0
const FIELD := "CrewLamps"

var warmth := 0.0
var _out := false
var _afraid := false
var _flicker := 0.0
var _field: Node3D
# How far a big one is open, and how large it is. A small one has no lid.
var _open := 1.0
var _size := 1.0
var _breath := 0.0
var _dazed := false


static func fit(pivot: Node3D, kind: String, world: Node) -> Node3D:
	var row: Dictionary = ROWS.get(kind, {})
	if row.is_empty() or pivot == null or world == null:
		return null
	var part := pivot.get_node_or_null(NodePath(String(row.part))) as Node3D
	if part == null:
		return null
	var lamp: Node3D = new()
	lamp.name = "CrewLamp"
	part.add_child(lamp)
	lamp.transform = Transform3D(Basis.IDENTITY, RecipeProps.relative_transform(part, pivot).affine_inverse() * (row.at as Vector3))
	lamp._field = _field_in(world)
	lamp._field.join(lamp)
	return lamp


static func fit_big(machine: Node3D, kind: String, world: Node) -> Node3D:
	var row: Dictionary = BIG.get(kind, {})
	var bone: int = machine.skeleton.find_bone(HEAD)
	if row.is_empty() or world == null or bone < 0:
		return null
	var holder := BoneAttachment3D.new()
	holder.name = "OnBigLamp"
	machine.skeleton.add_child(holder)
	holder.bone_name = HEAD
	var lamp: Node3D = new()
	lamp.name = "CrewLamp"
	lamp._size = row.size
	lamp._open = 0.0
	holder.add_child(lamp)
	# The bone lies on its back: its y points ahead and its z up.
	lamp.transform = Transform3D(Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP), Vector3(0.0, row.ahead, row.up))
	lamp._field = _field_in(world)
	lamp._field.join(lamp)
	return lamp


static func _field_in(world: Node) -> Node3D:
	var found := world.get_node_or_null(FIELD) as Node3D
	if found == null:
		found = CrewLampField.new()
		found.name = FIELD
		world.add_child(found)
	return found


func watch(delta: float, goal: float) -> void:
	if _out:
		return
	_afraid = false
	goal = clampf(goal, 0.0, 1.0)
	warmth = goal if goal >= warmth else maxf(goal, warmth - delta / FADE)


# A big one: awake or still waiting for the start, and how red. Below nothing it is out.
func stay(delta: float, awake: bool, red: float, motion: float) -> void:
	watch(delta, red)
	_dazed = red < 0.0
	_open = move_toward(_open, 1.0 if awake or red > 0.0 else 0.0, delta / OPENS_S)
	_breath = fmod(_breath + delta * motion / BREATH_S, 1.0)


# A machine that has lost: the lamp flickers, and never in the colour of danger.
func panic(delta: float, motion: float) -> void:
	if _out:
		return
	_afraid = true
	_flicker = fmod(_flicker + delta * FlashGuard.rate(PANIC_HZ), 1.0)
	warmth = 1.0 if motion <= 0.0 or _flicker < 0.5 else 0.0


func go_out() -> void:
	_out = true
	warmth = 0.0


func energy() -> float:
	return 0.0 if _out else (PEAK if _size > 1.0 else lerpf(REST, FlashGuard.spike(REST, PEAK), warmth * warmth))


func swell() -> float:
	return _size if _out or _size > 1.0 else lerpf(1.0, SWELL, warmth)


func lid() -> float:
	return lerpf(SLIT, 1.0, _open)


func rim() -> float:
	return RIM if _size > 1.0 else 0.0


func tint() -> float:
	if _out or _dazed:
		return 0.0
	if _size > 1.0:
		return lerpf(lerpf(BREATH.x, BREATH.y, 0.5 - 0.5 * cos(_breath * TAU)), 1.0, _open)
	return lerpf(REST_TINT, 1.0, warmth * warmth)


func _enter_tree() -> void:
	if is_instance_valid(_field):
		_field.join(self)


func danger() -> float:
	return 0.0 if _out or _afraid else warmth


func _exit_tree() -> void:
	if is_instance_valid(_field):
		_field.leave(self)
