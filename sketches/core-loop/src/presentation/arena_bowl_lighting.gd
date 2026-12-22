extends Node

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Parts := preload("res://src/presentation/brindle_parts.gd")
const FURNACE := preload("res://assets/models/world_one/fd_furnace_mouth.glb")
const Fx := preload("res://src/presentation/fx_library.gd")

# Only the cupola, its doors and the nearby deck react to pressure. Preserve
# the player's daylight, sky and fog throughout the entire fight.
var _mouth: Node3D
var _lamp: OmniLight3D
var _plates: Array[Node3D] = []
var _doors: Array[Node3D] = []
var _open := false
var _travel := 0.0
var _audio
var _world: Node


func bind(world: Node, _environment: Environment) -> void:
	_world = world
	_audio = world.audio() if world.has_method("audio") else null


func mount(mouth: Node3D) -> void:
	_mouth = mouth
	# Model faces -Z. The collision target is the centre of the throat,
	# with its local Y facing out at the incoming armour.
	var shell := Parts.mount(mouth, FURNACE)
	shell.rotation.x = PI * 0.5
	shell.position = shell.basis * Vector3(0, -3.85, 1.42)
	for hinge in ["Door_L", "Door_R"]:
		_doors.append(shell.find_child(hinge, true, false))
	for i in 4:
		_plates.append(shell.find_child("Plate_%d" % (i + 1), true, false))
	_lamp = _session_light("BrindleThroat", 3.2)
	_mouth.tree_exiting.connect(extinguish, CONNECT_ONE_SHOT)


func step(_phase: int, open: bool, delta: float) -> void:
	if not is_instance_valid(_mouth):
		return
	if open and not _open:
		if not MotionPrefs.reduced_motion:
			Fx.burst(_mouth, "steam_puff", _mouth.global_position + Vector3.UP, 18)
		if _audio != null:
			_audio.play_at("slammed", _mouth.global_position, -2.0, 0.81, "SFX", "smash_crack")
	_open = open
	_travel = move_toward(_travel, float(open), delta * 2.6)
	var amount := float(open) if MotionPrefs.reduced_motion else smoothstep(0.0, 1.0, _travel)
	for i in 2:
		_doors[i].rotation.y = (-1.0 if i else 1.0) * amount * 1.34
	if amount > 0.0:
		# The recessed firebrick back is 2.5 m behind the door.
		_lamp.global_position = _mouth.to_global(Vector3.DOWN * 1.15)
		_lamp.light_energy = FlashGuard.spike(4.0, 12.0) * amount
		_lamp.show()
	elif _lamp.visible:
		extinguish()


# Use the same iron shoes as the cranes. One flies free per crash.
func fit_crash_plates(count: int) -> void:
	var source := _plates.front() as MeshInstance3D
	var mount := source.get_parent_node_3d()
	for plate in _plates:
		plate.hide()
	_plates.clear()
	var centre := Vector3(0, 3.85, -0.75)
	for i in count:
		var plate := source.duplicate() as MeshInstance3D
		plate.name = "CrashPlate%d" % i
		mount.add_child(plate)
		var angle := TAU * i / count + PI / 2.0
		var out := Vector3(cos(angle), sin(angle), 0)
		plate.rotation.z = angle + PI / 4.0
		plate.position = centre + out * 3.1 - plate.basis * plate.get_aabb().get_center()
		plate.show()
		_plates.append(plate)


func fracture(count: int) -> void:
	var plate := _plates[count - 1]
	if MotionPrefs.reduced_motion:
		plate.hide()
		return
	var centre := plate.position + plate.basis * (plate as MeshInstance3D).get_aabb().get_center()
	var out := (centre - Vector3(0, 3.85, 0)).normalized()
	var fall := plate.create_tween().set_parallel()
	fall.tween_property(plate, "position", plate.position + 2.1 * out + Vector3.DOWN * 6.0, 0.56).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(plate, "rotation", Vector3(out.y, -out.x, 0.0) * 3.0, 0.56)
	fall.chain().tween_callback(plate.hide)


func extinguish() -> void:
	if is_instance_valid(_lamp):
		_lamp.light_energy = 0.0
		_lamp.position = Vector3.DOWN * 1000.0
		_lamp.hide()


func pour_light() -> OmniLight3D:
	return _session_light("BrindlePour", 15.0)


# Forward+ keeps light references across stage changes. Leave both
# lights under the session root and clear their overlaps before teardown.
func _session_light(label: String, reach: float) -> OmniLight3D:
	var light := _world.get_node_or_null(label) as OmniLight3D
	if light == null:
		light = OmniLight3D.new()
		light.name = label
		light.light_color = Color("ff9b38")
		light.omni_range = reach
		light.shadow_enabled = false
		light.hide()
		_world.add_child(light)
	return light
