extends Node

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")

# Only the cupola, its doors and the nearby deck react to pressure. Preserve
# the player's daylight, sky and fog throughout the entire fight.
var _mouth: MeshInstance3D
var _fire: StandardMaterial3D
var _lamp: MeshInstance3D
var _doors: Array[Node3D] = []
var _open := false
var _travel := 0.0
var _audio
var _world: Node


func bind(world: Node, _environment: Environment) -> void:
	_world = world
	_audio = world.audio() if world.has_method("audio") else null


func mount(mouth: MeshInstance3D) -> void:
	_mouth = mouth
	_fire = Palette.solid(Color("ff9832"), 0.48)
	_mouth.material_override = _fire
	var iron := Palette.solid(Palette.CHARCOAL)
	for i in 2:
		var hinge := Node3D.new()
		var side := 1.0 if i else -1.0
		hinge.position = Vector3(side * 2.24, 0.1, 0.0)
		_mouth.add_child(hinge)
		_doors.append(hinge)
		for j in 5:
			var plate := MeshInstance3D.new()
			var bar := BoxMesh.new()
			var z := (j - 2) * 0.82
			var length := sqrt(4.8 - z * z)
			bar.size = Vector3(length, 0.28, 0.69)
			plate.mesh = bar
			plate.material_override = iron
			plate.position = Vector3(side * (length * 0.5 - 2.24), 0.0, z)
			hinge.add_child(plate)
	_lamp = MeshInstance3D.new()
	var lens := SphereMesh.new()
	lens.radius = 0.95
	lens.height = 1.9
	_lamp.mesh = lens
	_lamp.material_override = Palette.unshaded(Color("ffdf74"))
	_lamp.position = Vector3(0, 0.65, -3.1)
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
		_doors[i].rotation.z = (-1.0 if i else 1.0) * amount * 1.34
	_lamp.visible = phase == 3
	_fire.emission_energy_multiplier = FlashGuard.emit(lerpf(0.48, 3.2, amount))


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
