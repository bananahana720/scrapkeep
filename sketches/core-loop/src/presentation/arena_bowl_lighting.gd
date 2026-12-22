extends Node

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Parts := preload("res://src/presentation/brindle_parts.gd")
const FURNACE := preload("res://assets/models/world_one/fd_furnace_mouth.glb")
const Fx := preload("res://src/presentation/fx_library.gd")

# Only the cupola, its doors and the nearby deck react to pressure. Preserve
# the player's daylight, sky and fog throughout the entire fight.
var _mouth: Node3D
var _fire: StandardMaterial3D
var _lamp: MeshInstance3D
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
	_fire = Palette.solid(Color("ff9832"), 0.48)
	var core := SurfaceTool.new()
	core.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		for corner: int in [i, i + 1]:
			var a := TAU * corner / 32.0
			core.add_vertex(Vector3(cos(a) * 1.95, 0, sin(a) * 1.95))
		core.add_vertex(Vector3(0, -0.7, 0))
	core.generate_normals()
	var crucible := MeshInstance3D.new()
	crucible.mesh = core.commit()
	crucible.material_override = _fire
	mouth.add_child(crucible)
	# Model faces -Z. The collision target is the centre of the throat,
	# with its local Y facing out at the incoming armour.
	var shell := Parts.mount(mouth, FURNACE)
	shell.rotation.x = PI * 0.5
	shell.position = shell.basis * Vector3(0, -3.85, 1.42)
	for hinge in ["Door_L", "Door_R"]:
		_doors.append(shell.find_child(hinge, true, false))
	for i in 4:
		_plates.append(shell.find_child("Plate_%d" % (i + 1), true, false))
	_lamp = MeshInstance3D.new()
	var lens := SphereMesh.new()
	lens.radius = 0.95
	lens.height = 1.9
	_lamp.mesh = lens
	_lamp.material_override = Palette.unshaded(Color("ffdf74"))
	_lamp.position = Vector3(0, 0.65, 3.1)
	_mouth.add_child(_lamp)
	_lamp.hide()


func step(phase: int, open: bool, delta: float) -> void:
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
	_lamp.visible = phase == 3
	_fire.emission_energy_multiplier = FlashGuard.emit(lerpf(0.48, 3.2, amount))


func fracture(count: int) -> void:
	var plate := _plates[count - 1]
	if MotionPrefs.reduced_motion:
		plate.hide()
		return
	var out := (plate.position - Vector3(0, 3.85, 0)).normalized()
	var fall := plate.create_tween().set_parallel()
	fall.tween_property(plate, "position", plate.position + 2.1 * out + Vector3.DOWN * 6.0, 0.56).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(plate, "rotation", Vector3(out.y, -out.x, 0.0) * 3.0, 0.56)
	fall.chain().tween_callback(plate.hide)


func extinguish() -> void:
	if is_instance_valid(_fire):
		_fire.emission_enabled = false
		_lamp.hide()


# Forward+ keeps light references across stage changes. Leave the one
# bounce under the session root, dark between pours and on a retry.
func pour_light() -> OmniLight3D:
	var light := _world.get_node_or_null("BrindlePour") as OmniLight3D
	if light == null:
		light = OmniLight3D.new()
		light.name = "BrindlePour"
		light.light_color = Color("ff9b38")
		light.omni_range = 15.0
		light.shadow_enabled = false
		light.hide()
		_world.add_child(light)
	return light
