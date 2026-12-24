extends Node

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Parts := preload("res://src/presentation/brindle_parts.gd")
const FURNACE := preload("res://assets/models/world_one/fd_furnace_mouth.glb")
const Fx := preload("res://src/presentation/fx_library.gd")

const FoleyAudio := preload("res://src/presentation/foley_audio.gd")

const PLATE_FLIGHT := 1.5
const ROAR := "res://assets/audio/world/camp_fire.wav"
const ROAR_DB := -4.0
const ROAR_PITCH := 0.55
# How far the mouth has to turn from the lens before its light climbs to the crown, and back.
const AWAY := Vector2(-0.1, 0.15)
const CROWN := Vector3(0.0, 3.5, 2.6)
# The doors never quite meet: at rest the fire shows in the gap.
const AJAR := 0.1
const FIRE_RADIUS := 2.05
const FIRE_DEEP := 0.35
const FIRE_COLOURS := [Color("6e2a0c"), Color("ff7a1c"), Color("ffb347"), Color("ffe2a6")]
const SPARK_S := 0.28

# Only the cupola, its doors and the nearby deck react to pressure. Preserve
# the player's daylight, sky and fog throughout the entire fight.
var _mouth: Node3D
var _lamp: OmniLight3D
var _plates: Array[Node3D] = []
var _embers: Array[MeshInstance3D] = []
var _heat := 0.0
var _bolted := Transform3D.IDENTITY
var _doors: Array[Node3D] = []
var _open := false
var _travel := 0.0
var _audio
var _world: Node
var _fire := 0.0
var _away := false
var _climb := 0.0
var _roar: AudioStreamPlayer3D
var _sheet: MeshInstance3D
var _spark := 0.0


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
	_bolted = _plates[0].transform
	_lamp = _session_light("BrindleThroat", 3.2)
	_fire = 0.0
	_away = false
	_climb = 0.0
	_roar = FoleyAudio.spatial_player("FurnaceRoar", FoleyAudio.looped_wav(ROAR, true), FoleyAudio.sfx_bus(), -80.0, 16.0, 140.0, mouth)
	_roar.pitch_scale = ROAR_PITCH
	_sheet = _fire_sheet(mouth)
	_mouth.tree_exiting.connect(extinguish, CONNECT_ONE_SHOT)


# `fire` is how hard the furnace burns. Below nothing it only follows its doors.
func step(_phase: int, open: bool, delta: float, fire := -1.0) -> void:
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
		_doors[i].rotation.y = (-1.0 if i else 1.0) * maxf(amount, AJAR if fire >= 0.0 else 0.0) * 1.34
	_fire = lerpf(_fire, maxf(fire, 0.0), 1.0 - exp(-delta / 0.09))
	amount = maxf(amount if fire < 0.0 else _fire, _heat * 0.8)
	_sound(amount if fire >= 0.0 else 0.0)
	_sheet.visible = fire >= 0.0
	_sheet.material_override.albedo_color = _fire_colour(FlashGuard.spike(minf(_fire, 1.0), _fire))
	_throw_sparks(delta, fire)
	_climb = move_toward(_climb, float(fire >= 0.0 and _faces_away()), delta * 4.0)
	if amount > 0.0:
		# The recessed firebrick back is 2.5 m behind the door. From behind the light shows over the crown.
		_lamp.global_position = _mouth.to_global(Vector3.DOWN * 1.15).lerp(_crown(), smoothstep(0.0, 1.0, _climb))
		_lamp.light_energy = FlashGuard.spike(4.0, 12.0) * amount
		_lamp.show()
	elif _lamp.visible:
		extinguish()


# What it shows: how far the doors stand open, how hard it burns and whether its light is over the crown.
func throat() -> Dictionary:
	return {"open": _travel, "fire": _fire, "over": _climb}


# On top of the furnace and to its back, so that the roof and the rear wall catch the light.
func _crown() -> Vector3:
	return _mouth.global_position + Vector3.UP * CROWN.y - _mouth.global_basis.y.slide(Vector3.UP).normalized() * CROWN.z


# A round sheet of fire just behind the doors, made like the embers behind the crash plates.
func _fire_sheet(mouth: Node3D) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = FIRE_RADIUS
	disc.bottom_radius = FIRE_RADIUS
	disc.height = 0.04
	disc.radial_segments = 24
	disc.rings = 1
	var built := ArrayMesh.new()
	built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, disc.get_mesh_arrays())
	# The worn iron's own blotches break the fire up, so that it is no painted disc.
	var burning := Palette.unshaded(FIRE_COLOURS[0])
	burning.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
	var sheet := MeshInstance3D.new()
	sheet.name = "ThroatFire"
	sheet.mesh = built
	sheet.material_override = burning
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mouth.add_child(sheet)
	sheet.position = Vector3.DOWN * FIRE_DEEP
	sheet.hide()
	return sheet


# Dull at rest, orange for a hanging load, yellow for a hooked one, pale for the one flare.
static func _fire_colour(heat: float) -> Color:
	var stops := [0.1, 0.6, 1.0, 1.4]
	for i in 3:
		if heat <= stops[i + 1]:
			return FIRE_COLOURS[i].lerp(FIRE_COLOURS[i + 1], clampf(inverse_lerp(stops[i], stops[i + 1], heat), 0.0, 1.0))
	return FIRE_COLOURS[3]


# Sparks over the roof while it burns for a load, so that it is seen from behind as well.
func _throw_sparks(delta: float, fire: float) -> void:
	_spark -= delta
	if fire < 0.5 or _spark > 0.0 or MotionPrefs.reduced_motion:
		return
	_spark = SPARK_S
	Fx.burst(_mouth, "brass_spark", _mouth.global_position + Vector3.UP * (CROWN.y + 0.6), 5 if fire < 1.0 else 9)


func _faces_away() -> bool:
	var lens := _mouth.get_viewport().get_camera_3d()
	if lens == null:
		return false
	var facing := _mouth.global_position.direction_to(lens.global_position).dot(_mouth.global_basis.y.normalized())
	_away = facing < (AWAY.y if _away else AWAY.x)
	return _away


func _sound(loud: float) -> void:
	if loud < 0.02:
		_roar.stop()
		return
	_roar.volume_db = ROAR_DB + linear_to_db(clampf(loud, 0.0, 1.0))
	if not _roar.playing:
		_roar.play()


# Use the same iron shoes as the cranes. One flies free per crash.
func fit_crash_plates(count: int) -> void:
	var source := _plates.front() as MeshInstance3D
	var mount := source.get_parent() as Node3D
	for plate in _plates:
		plate.hide()
	_plates.clear()
	_embers.clear()
	_heat = 0.0
	var centre := Vector3(0, 3.85, -0.75)
	for i in count:
		var plate := source.duplicate() as MeshInstance3D
		# The first shoe may have flown off in the crane phase. Start from where it was bolted on.
		plate.top_level = false
		plate.transform = _bolted
		plate.name = "CrashPlate%d" % i
		mount.add_child(plate)
		var angle := TAU * i / count + PI / 2.0
		var out := Vector3(cos(angle), sin(angle), 0)
		plate.rotation.z = angle + PI / 4.0
		plate.position = centre + out * 3.1 - plate.basis * plate.get_aabb().get_center()
		plate.show()
		_plates.append(plate)
		_embers.append(_ember(mount, plate, i))


# The furnace fire in the gap a plate leaves, the size of the plate and just behind it.
func _ember(mount: Node3D, plate: MeshInstance3D, i: int) -> MeshInstance3D:
	var box := plate.get_aabb()
	var face := QuadMesh.new()
	face.size = Vector2(box.size.x, box.size.y) * 0.94
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ember := MeshInstance3D.new()
	ember.name = "CrashEmber%d" % i
	ember.mesh = face
	ember.material_override = fire
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(ember)
	ember.transform = Transform3D(plate.basis, plate.transform * box.get_center() + Vector3.BACK * 0.12)
	ember.hide()
	return ember


# One crash, one plate: it bursts off towards the ball and the fire behind it stays open, a step
# brighter each time.
func fracture(count: int) -> void:
	if count < 1 or count > _plates.size():
		return
	var plate := _plates[count - 1] as MeshInstance3D
	if count <= _embers.size():
		_heat = float(count) / _plates.size()
		_embers[count - 1].show()
	for ember in _embers:
		ember.material_override.albedo_color = Color("ff7a1c").lerp(Color("ffd58a"), _heat)
	if MotionPrefs.reduced_motion:
		plate.hide()
		return
	var from := plate.global_transform
	var middle := plate.get_aabb().get_center()
	var out := (from * middle - _mouth.global_position).slide(_mouth.global_basis.y.normalized()).normalized()
	var launch := _mouth.global_basis.y.normalized() * 15.0 + out * 5.0 + Vector3.UP * 9.0
	var spin := launch.cross(Vector3.UP).normalized()
	Fx.burst(_mouth, "brass_spark", from * middle, 26)
	plate.top_level = true
	plate.create_tween().tween_method(_fly.bind(plate, from, middle, launch, spin), 0.0, PLATE_FLIGHT, PLATE_FLIGHT)
	plate.create_tween().tween_callback(plate.hide).set_delay(PLATE_FLIGHT)


static func _fly(t: float, plate: MeshInstance3D, from: Transform3D, middle: Vector3, launch: Vector3, spin: Vector3) -> void:
	var centre := from * middle + launch * t + Vector3.DOWN * 13.0 * t * t
	var turned := Basis(spin, -8.0 * t) * from.basis
	plate.global_transform = Transform3D(turned, centre - turned * middle)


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
