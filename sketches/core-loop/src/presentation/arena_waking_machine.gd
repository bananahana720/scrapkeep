extends Node3D

# The sorter rides a circular overhead gantry. Its work head leads the arm
# on the way back and travels down the inside of the last turn to lay track.
const Floors := preload("res://src/boss/waking_floors.gd")
const Props := preload("res://src/core/craft_prop_meshes.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const MODELS := "res://assets/models/bosses/"

var _iron: StandardMaterial3D
var _joint: StandardMaterial3D
var _brass: StandardMaterial3D
var _lamp: StandardMaterial3D
var _lens: StandardMaterial3D
var _head := Node3D.new()
var _rotor := Node3D.new()
var _hub := Node3D.new()
var _rail := Node3D.new()
var _jaws: Array[Node3D] = []
var _lamps: Array[Node3D] = []
var _pupils: Array[Node3D] = []
var _at_impact := Vector3.ZERO
var _parts := {}
var _glow: OmniLight3D
var _look: OmniLight3D
var _ram := Node3D.new()
var _hand := Node3D.new()


func build(steel: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	_iron = steel.duplicate()
	_joint = stone.duplicate()
	_brass = steel.duplicate()
	_brass.albedo_color = Color("ff9e50")
	_brass.emission_enabled = true
	_brass.emission = Color("da631b")
	_brass.emission_energy_multiplier = 0.08
	_brass.metallic = 0.62
	_lamp = Palette.solid(Color("ff982e"), 2.2)
	_lens = Palette.solid(Color("fff1a4"), 3.1)
	for mat in [_iron, _joint, _brass, _lamp, _lens]:
		Palette.fade_scenery(mat)
		mat.distance_fade_min_distance = 6.0
		mat.distance_fade_max_distance = 9.5
	# Use just the castings, independent of the legacy shaft animations.
	for file in ["boss_waking_base", "boss_waking_kit", "waking_hatch_frame", "waking_drill_crown"]:
		var path: String = MODELS + file + ".glb"
		if ResourceLoader.exists(path):
			var scene := (load(path) as PackedScene).instantiate()
			for view in scene.find_children("*", "MeshInstance3D", true, false):
				_parts[String(view.name)] = view.mesh
			scene.free()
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


func _cast(at: Node3D, part: String, p: Vector3, mat: Material, size: float) -> MeshInstance3D:
	var mesh: Mesh = _parts.get(part)
	if mesh == null:
		mesh = Props.bevel_prop_box(Vector3.ONE)
	var node := _view(at, mesh, p, mat)
	node.scale = Vector3.ONE * size
	return node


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
	_cast(_head, "BellHousing", Vector3.ZERO, _iron, 1.58)
	_cast(_head, "CeilingCollar", Vector3.UP * 2.4, _brass, 1.36)
	_hoop(_head, Vector3.UP * 2, 5.35, 0.18, _lamp)
	_cast(_head, "WakingHatchBody", Vector3.BACK * 4.1, _brass, 1.75).rotation.y = PI
	_cast(_head, "WakingHatchSeams", Vector3.BACK * 4.1, _lamp, 1.75).rotation.y = PI
	# A bright central pupil inside a dark socket. Even edge on, the two
	# pincers and the sloping brass brow identify the same head.
	_wheel(_head, Vector3.BACK * 4.9, 2.14, 1.4, _joint).rotation.x = PI / 2
	_hoop(_head, Vector3.BACK * 5.61, 1.86, 0.20, _brass).rotation.x = PI / 2
	_hoop(_head, Vector3.BACK * 5.65, 1.54, 0.11, _lamp).rotation.x = PI / 2
	_cast(_head, "CoreLive", Vector3.BACK * 5.47, _lens, 1.12)
	_wheel(_head, Vector3.BACK * 6.62, 0.57, 0.3, _joint).rotation.x = PI / 2
	_bar(_head, Vector3(0.3, 0.3, 6.81), Vector3(0.35, 0.35, 0.14), _lens)
	for side in [-1, 1]:
		var jaw := Node3D.new()
		_head.add_child(jaw)
		_jaws.append(jaw)
		jaw.position = Vector3(side * 4.2, -0.3, 2.9)
		_wheel(jaw, Vector3.ZERO, 1.32, 1.65, _brass).rotation.x = PI / 2
		_wheel(jaw, Vector3.BACK * 0.93, 0.87, 0.33, _iron).rotation.x = PI / 2
		_cast(jaw, "VaneCasting0", Vector3.ZERO, _iron, 0.77)
		_bar(jaw, Vector3(-side * 0.76, -4.8, 0), Vector3(2.5, 0.85, 1.75), _brass).rotation.z = -side * 0.46
		_bar(jaw, Vector3(0, -2.75, 0.79), Vector3(0.4, 2.4, 0.32), _lamp)
		_bar(_head, Vector3(side * 2.1, 2.37, 4.55), Vector3(4.7, 0.83, 1.6), _brass).rotation.z = side * 0.14
	_cast(_rotor, "WakingCrownBody", Vector3.DOWN * 1.1, _iron, 1.12)
	_cast(_rotor, "WakingCrownSeams", Vector3.DOWN * 1.1, _lamp, 1.12)


func _build_hub() -> void:
	_wheel(_hub, Vector3.UP * 1.95, 5.6, 4.0, _joint)
	_cast(_hub, "CollarBedrock", Vector3.UP * 3.6, _brass, 4.1)
	_hoop(_hub, Vector3.UP * 4.1, 5.6, 0.18, _lamp)
	_wheel(_hub, Vector3.UP * 4.4, 3.8, 2.0, _iron)
	for i in 12:
		var a := TAU * i / 12
		var rib := _bar(_hub, Vector3(0, 2.25, 5.5).rotated(Vector3.UP, a), Vector3(1.3, 3.3, 0.7), _iron)
		rib.rotation.y = a
	# The press fits a board vertically, then lets go as the ball arrives.
	for side in [-1, 1]:
		_bar(_hand, Vector3(4.5, 0, side * 1.2), Vector3(9, 0.82, 0.7), _iron)
		_bar(_hand, Vector3(8, -1.7, side * 1.2), Vector3(0.9, 4.2, 0.9), _brass)
	_bar(_hand, Vector3(8, -3.7, 0), Vector3(1.1, 0.46, 4.8), _lamp)
	_wheel(_ram, Vector3.ZERO, 2.3, 1.0, _brass)
	_hoop(_ram, Vector3.DOWN * 0.5, 2.1, 0.19, _lamp)
	_cast(_ram, "WakingCrownBody", Vector3.UP * 2.1, _iron, 0.8).rotation.x = PI
	_cast(_ram, "WakingCrownSeams", Vector3.UP * 2.1, _lamp, 0.8).rotation.x = PI


func _build_rail() -> void:
	# Six powered carriages around the shaft, one for each radial leaf.
	# A pair of continuous tracks runs through the yokes.
	for y in [3.4, 8.7]:
		_hoop(_rail, Vector3.UP * y, 34.5, 0.68, _iron)
		_hoop(_rail, Vector3.UP * y, 33.77, 0.16, _brass)
	for i in Floors.LEAVES:
		var yoke := Node3D.new()
		_rail.add_child(yoke)
		yoke.position = Floors.spoke(i) * 34
		yoke.rotation.y = i * Floors.ARC + PI
		var face := Vector3(0, 6.1, 0)
		_cast(yoke, "BellHousing", face, _iron, 1.2)
		_cast(yoke, "WakingHatchBody", face + Vector3.BACK * 2.9, _brass, 1.65).rotation.y = PI
		var lamp := Node3D.new()
		yoke.add_child(lamp)
		_lamps.append(lamp)
		_cast(lamp, "WakingHatchSeams", face + Vector3.BACK * 2.9, _lamp, 1.65).rotation.y = PI
		_hoop(lamp, face + Vector3.BACK * 4.2, 1.35, 0.16, _lamp).rotation.x = PI / 2
		# The same pupil, brow and claws as the main head. When the
		# player banks away, the machines on the track still follow them.
		_wheel(lamp, face + Vector3.BACK * 4.31, 1.28, 0.3, _lens).rotation.x = PI / 2
		var pupil := _wheel(lamp, face + Vector3.BACK * 4.54, 0.59, 0.24, _joint)
		pupil.rotation.x = PI / 2
		_pupils.append(pupil)
		for side in [-1, 1]:
			_bar(yoke, face + Vector3(side * 2.1, 2.1, 3.7), Vector3(4.3, 0.75, 1.6), _brass).rotation.z = side * 0.15
			_bar(yoke, face + Vector3(side * 3.7, -3.6, 2.8), Vector3(2.8, 1.1, 2.7), _iron).rotation.z = side * 0.28
			_bar(yoke, face + Vector3(side * 4.15, 0, 1.8), Vector3(1.15, 7.6, 1.55), _brass).rotation.z = side * 0.17
			_bar(lamp, face + Vector3(side * 4.15, 0, 2.63), Vector3(0.25, 4.0, 0.2), _lamp).rotation.z = side * 0.17


func work(f: Floors, floor_y: float) -> void:
	position.y = floor_y
	var k := f.current_floor()
	var t := 0.0 if Motion.reduced_motion else f.age
	_rail.rotation.y = t * 0.082
	var target := f.ball_at.rotated(Vector3.UP, -_rail.rotation.y)
	for i in _pupils.size():
		var sight := (target - Floors.spoke(i) * 34).normalized()
		_pupils[i].position.x = 0.66 * sight.dot(Floors.spoke(i).cross(Vector3.UP))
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
	Guard.set_emission(_lens, 1.0 - t, 3.1 * (1.0 - t))
	if _look != null:
		_look.light_energy = Guard.info(2.4) * (1.0 - t)
	# The blow sends the work head down the rail, well clear of the
	# flight from the crest. The player sees the eye shut as it falls.
	var recoil := smoothstep(0.0, 0.84, t)
	_head.position = _at_impact - _head.basis.z * (18.0 * recoil)
	_head.position.y -= 10.0 * smoothstep(0.18, 1.0, t)
	for i in _jaws.size():
		_jaws[i].rotation.z = (1 if i else -1) * (0.12 + recoil * 0.75)
