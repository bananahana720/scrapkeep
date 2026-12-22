extends Node3D

# The sorter rides a circular overhead gantry. Its work head leads the arm
# on the way back and travels down the inside of the last turn to lay track.
const Floors := preload("res://src/boss/waking_floors.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Props := preload("res://src/core/craft_prop_meshes.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const MODELS := "res://assets/models/bosses/"
const MODEL_STEMS := [
	"waking_eye_head",
	"waking_crown_back",
	"waking_broom",
	"waking_chute",
	"waking_fitter",
	"waking_patch",
	"waking_steel_rib",
	"waking_leaf_fastener",
	"waking_climb_plank",
	"waking_climb_bolt",
	"waking_falling_slab",
	"waking_rail_carriage",
	"waking_hub_collar",
]

static var _prewarmed := {}
static var _requested := false

var _iron: StandardMaterial3D
var _iron_vc: StandardMaterial3D
var _joint: StandardMaterial3D
var _joint_vc: StandardMaterial3D
var _brass: StandardMaterial3D
var _lamp: StandardMaterial3D
var _jaw_lamp: StandardMaterial3D
var _carriage_lamp: StandardMaterial3D
var _lens: StandardMaterial3D
var _glass: StandardMaterial3D
var _head := Node3D.new()
var _rotor := Node3D.new()
var _eyelid: Node3D
var _pupil: Node3D
var _iris_outer: Array[Node3D] = []
var _iris_inner: Array[Node3D] = []
var _hub := Node3D.new()
var _rail := Node3D.new()
var _jaws: Array[Node3D] = []
var _lamps: Array[Node3D] = []
var _at_impact := Vector3.ZERO
var _glow: OmniLight3D
var _look: OmniLight3D
var _ram := Node3D.new()
var _hand := Node3D.new()


static func prepare_models() -> void:
	if _requested:
		return
	_requested = true
	for stem in MODEL_STEMS:
		var path: String = MODELS + stem + ".glb"
		if _prewarmed.has(stem):
			continue
		if not AppShell.headless() and ResourceLoader.exists(path) \
				and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)


static func warm_models() -> bool:
	for stem in MODEL_STEMS:
		if _prewarmed.has(stem):
			continue
		var path: String = MODELS + stem + ".glb"
		if not ResourceLoader.exists(path):
			_prewarmed[stem] = null
			return false
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_prewarmed[stem] = ResourceLoader.load_threaded_get(path)
		else:
			_prewarmed[stem] = load(path)
		return false
	return true


static func settle_models() -> void:
	for stem in MODEL_STEMS:
		var path: String = MODELS + stem + ".glb"
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
	_prewarmed.clear()
	_requested = false


static func reset_for_tests() -> void:
	settle_models()
	_prewarmed.clear()
	_requested = false


static func take_model(stem: String) -> PackedScene:
	if _prewarmed.has(stem):
		return _prewarmed[stem] as PackedScene
	var path: String = MODELS + stem + ".glb"
	var packed: PackedScene = null
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		packed = ResourceLoader.load_threaded_get(path) as PackedScene
	elif ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	_prewarmed[stem] = packed
	return packed


func build(steel: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	_iron = steel.duplicate()
	_iron_vc = steel.duplicate()
	_iron_vc.vertex_color_use_as_albedo = true
	_iron_vc.roughness = 0.56
	_iron_vc.metallic = 0.52
	_iron_vc.uv1_world_triplanar = false
	_joint = stone.duplicate()
	_joint_vc = stone.duplicate()
	_joint_vc.vertex_color_use_as_albedo = true
	_joint_vc.uv1_world_triplanar = false
	_brass = steel.duplicate()
	_brass.albedo_color = Color("ff9e50")
	_brass.emission_enabled = true
	_brass.emission = Color("da631b")
	_brass.emission_energy_multiplier = 0.06
	_brass.metallic = 0.62
	_lamp = Palette.solid(Color("ff982e"), 1.35)
	_jaw_lamp = Palette.solid(Color("c8842a"), 0.72)
	_carriage_lamp = StandardMaterial3D.new()
	_carriage_lamp.albedo_color = Color("2a2622")
	_carriage_lamp.roughness = 0.42
	_carriage_lamp.metallic = 0.25
	_lens = Palette.solid(Color("ffaa36"), 2.65)
	_glass = StandardMaterial3D.new()
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_texture = load("res://assets/textures/bosses/waking_eye_glass_albedo.png")
	_glass.roughness_texture = load("res://assets/textures/bosses/waking_eye_glass_rough.png")
	_glass.roughness = 1.0
	_glass.metallic = 0.08
	_glass.clearcoat_enabled = true
	_glass.clearcoat = 0.65
	_glass.clearcoat_roughness = 0.12
	_glass.cull_mode = BaseMaterial3D.CULL_BACK
	_glass.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for mat in [_iron, _iron_vc, _joint, _joint_vc, _brass, _lamp, _jaw_lamp, _carriage_lamp, _lens, _glass]:
		Palette.fade_scenery(mat)
		mat.distance_fade_min_distance = 2.0
		mat.distance_fade_max_distance = 4.2
	for part in [_hub, _head, _rail, _hand, _ram]:
		add_child(part)
	_head.add_child(_rotor)
	_build_face()
	_build_rail()
	_build_hub()


func light(eye: OmniLight3D, furnace: OmniLight3D) -> void:
	_look = eye
	_glow = furnace
	_look.reparent(_head, false)
	_look.position = Vector3(0, 0, 5.4)
	_glow.reparent(self, false)


func _view(at: Node3D, mesh: Mesh, p: Vector3, mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(view)
	view.position = p
	return view


func _bar(at: Node3D, p: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	return _view(at, Props.bevel_prop_box(size), p, mat)


func _wheel(at: Node3D, p: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 16
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	return _view(at, mesh, p, mat)


func _hoop(at: Node3D, p: Vector3, r: float, width: float, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = r - width
	mesh.outer_radius = r + width
	mesh.rings = 64
	mesh.ring_segments = 8
	return _view(at, mesh, p, mat)


func _build_face() -> void:
	_head.name = "SorterHead"
	var packed := take_model("waking_eye_head")
	if packed != null:
		var scene := packed.instantiate() as Node3D
		scene.name = "EyeHeadModel"
		_head.add_child(scene)
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var nm := String(view.name)
			if nm == "HeadLamp":
				view.material_override = _lens
			elif nm == "EyeLens":
				view.material_override = _glass
				view.sorting_offset = 2.0
			elif nm.ends_with("Lamp"):
				view.material_override = _jaw_lamp
			else:
				view.material_override = _iron_vc
		_eyelid = scene.find_child("EyeLid", true, false) as Node3D
		_pupil = scene.find_child("EyePupil", true, false) as Node3D
		_iris_outer.clear()
		_iris_inner.clear()
		for i in 8:
			var bo := scene.find_child("IrisOuter_%d" % i, true, false) as Node3D
			if bo != null:
				_iris_outer.append(bo)
			var bi := scene.find_child("IrisInner_%d" % i, true, false) as Node3D
			if bi != null:
				_iris_inner.append(bi)
		set_eye_sleep(0.0)
		var jl := scene.find_child("Jaw_L", true, false) as Node3D
		var jr := scene.find_child("Jaw_R", true, false) as Node3D
		if jl != null and jr != null:
			_jaws = [jl, jr]
		var rt := scene.find_child("Rotor", true, false) as Node3D
		if rt != null:
			_rotor = rt
		return
	push_error("arena_waking_machine: missing waking_eye_head")


# Articulated eyelid, counter-wound iris blades, and filament glow (0.0 awake, 1.0 half-down asleep).
func set_eye_sleep(sleep_t: float) -> void:
	var s := clampf(sleep_t, 0.0, 1.0)
	if _eyelid != null:
		_eyelid.rotation.x = lerpf(-0.82, -0.05, s)
	for b in _iris_outer:
		b.rotation.z = lerpf(0.0, 0.44, s)
	for b in _iris_inner:
		b.rotation.z = lerpf(0.0, -0.44, s)
	if _lens != null:
		Guard.set_emission(_lens, 1.0, lerpf(2.65, 1.35, s))


func _build_hub() -> void:
	var collar_packed := take_model("waking_hub_collar")
	if collar_packed != null:
		var collar := collar_packed.instantiate() as Node3D
		collar.name = "HubCollarModel"
		_hub.add_child(collar)
		for view: MeshInstance3D in collar.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var nm := String(view.name)
			if nm == "CollarLamp":
				view.material_override = _jaw_lamp
			elif nm == "CollarStone":
				view.material_override = _joint_vc
			else:
				view.material_override = _iron_vc
	else:
		push_error("arena_waking_machine: missing waking_hub_collar")
	# The press fits a board vertically, then lets go as the ball arrives.
	for side in [-1, 1]:
		_bar(_hand, Vector3(4.5, 0, side * 1.2), Vector3(9, 0.82, 0.7), _iron)
		_bar(_hand, Vector3(8, -1.7, side * 1.2), Vector3(0.9, 4.2, 0.9), _brass)
	_bar(_hand, Vector3(8, -3.7, 0), Vector3(1.1, 0.46, 4.8), _lamp)
	_wheel(_ram, Vector3.ZERO, 2.3, 1.0, _brass)
	_hoop(_ram, Vector3.DOWN * 0.5, 2.1, 0.19, _lamp)
	_wheel(_ram, Vector3.UP * 1.5, 1.75, 1.8, _iron)
	_hoop(_ram, Vector3.UP * 2.1, 1.68, 0.14, _jaw_lamp)


func _build_rail() -> void:
	# Six powered maintenance carriages around the shaft, one for each radial leaf.
	# A pair of continuous tracks runs through the bogies; only the boss has an eye.
	for y in [3.4, 8.7]:
		_hoop(_rail, Vector3.UP * y, 34.5, 0.68, _iron)
		_hoop(_rail, Vector3.UP * y, 33.77, 0.16, _brass)
	var carriage_packed := take_model("waking_rail_carriage")
	if carriage_packed == null:
		push_error("arena_waking_machine: missing waking_rail_carriage")
		return
	for i in Floors.LEAVES:
		var yoke := Node3D.new()
		_rail.add_child(yoke)
		yoke.position = Floors.spoke(i) * 34
		yoke.rotation.y = i * Floors.ARC + PI
		var carriage := carriage_packed.instantiate() as Node3D
		carriage.position = Vector3(0, 6.1, 0)
		yoke.add_child(carriage)
		for view: MeshInstance3D in carriage.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if String(view.name) == "CarriageLamp":
				view.material_override = _carriage_lamp
				_lamps.append(view)
			else:
				view.material_override = _iron_vc


func work(f: Floors, floor_y: float) -> void:
	position.y = floor_y
	var k := f.current_floor()
	var t := 0.0 if Motion.reduced_motion else f.age
	_rail.rotation.y = t * 0.082
	_hub.visible = k == 3
	_hub.rotation.y = f.broom
	if _glow != null:
		_glow.visible = k < 3 and k > 0
		_glow.position = f.hump + Vector3.UP * 3.4
		_glow.light_energy = Guard.spike(3.0, 4.0 + 3.2 * f.bite_rise)
	var press := maxf(f.bite_rise, f.bite_left)
	var look := f.ball_at
	_hand.visible = k == 0
	_ram.visible = k == 0
	if k == 0:
		_lay_track(f)
	elif k == 3:
		_head.position = Vector3.UP * (7.2 + sin(t * 1.5) * 0.24)
		if f.reversing > 0.0:
			# The head checks the return path before the clutch engages.
			var wind := sin(PI * f.reversing / Floors.REVERSE_TIME)
			look = look.lerp(Vector3.BACK.rotated(Vector3.UP, f.broom - 1.2) * Floors.RING, wind)
			press = wind
	else:
		# Keep the bell inboard of the bit. Lift the jaws clear of the
		# roll line when the ball passes directly beneath the housing.
		var pivot := f.hump * 0.48
		var lift := 1.0 - smoothstep(6.0, 14.0, pivot.distance_to(look))
		_head.position = pivot + Vector3.UP * (6.8 + 4.8 * lift + 1.35 * f.bite_rise + sin(t * 1.4) * 0.3)
	if k != 0:
		var axis := look - _head.position
		if Vector2(axis.x, axis.z).length_squared() > 0.25:
			_head.rotation.y = atan2(axis.x, axis.z)
	_rotor.rotation.y = t * 1.5 + press * 2.0
	for i in 2:
		_jaws[i].rotation.z = (1 if i else -1) * (0.12 + press * 0.54 + sin(t * 2.0) * 0.09)


func _lay_track(f: Floors) -> void:
	var a := minf(Floors.RAMP_ARC, f.built_angle + 0.70)
	var at := f.ramp_at(a)
	var radial := f.ramp_line.rotated(Vector3.UP, a)
	var step := a * Floors.RAMP_STEPS / Floors.RAMP_ARC
	var end := smoothstep(Floors.RAMP_ARC - 0.7, Floors.RAMP_ARC, a)
	var offset := radial.rotated(Vector3.UP, PI * 0.5)
	var lift := 4.1 + 1.5 * smoothstep(1.0, 2.0, a) + end * 1.2
	_head.position = at - radial * 8 + offset * 3.8 * end + Vector3.UP * lift
	_at_impact = _head.position
	var face := f.ball_at - _head.position
	_head.rotation.y = atan2(face.x, face.z)
	_hand.position = at - radial * 8 + Vector3.UP * (4.65 + 0.6 * absf(sin(step * PI)) + end * 2)
	_hand.rotation.y = atan2(radial.x, radial.z) - PI * 0.5
	_ram.position = f.bolt_at() + Vector3.UP * 3.05
	_ram.visible = end > 0.0
	_rail.position.y = at.y * 0.75


func seat(bolt: Vector3, t: float) -> void:
	_ram.position = bolt + Vector3.UP * 3.05
	_hand.position.y = _ram.position.y + 3.6
	_ram.rotation.y = t * PI
	for i in _lamps.size():
		_lamps[i].visible = t < (i + 1) * 0.14
	Guard.set_emission(_lens, 1.0 - t, 2.65 * (1.0 - t))
	if _look != null:
		_look.light_energy = Guard.info(2.4) * (1.0 - t)
	# The blow sends the work head down the rail, well clear of the
	# flight from the crest. The player sees the eye shut as it falls.
	var recoil := smoothstep(0.0, 0.84, t)
	_head.position = _at_impact - _head.basis.z * (18.0 * recoil)
	_head.position.y -= 10.0 * smoothstep(0.18, 1.0, t)
	for i in _jaws.size():
		_jaws[i].rotation.z = (1 if i else -1) * (0.12 + recoil * 0.75)
