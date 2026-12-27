extends RefCounted

const Forge := preload("res://src/presentation/pilot_forge.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

const HEAD_GLBS := {
	"Ratchet": "res://assets/models/world_one/pilot_ratchet_wheel.glb",
	"Pinion": "res://assets/models/world_one/pilot_pinion_wing.glb",
	"Semaphore": "res://assets/models/world_one/pilot_semaphore_flag.glb",
	"Mirror": "res://assets/models/world_one/pilot_mirror_fin.glb",
	"Spool": "res://assets/models/world_one/pilot_spool_drum.glb",
}

const ARM_SPECS := {
	"Ratchet": {"anchor": Vector3(0.62, 0.34, 0.14), "elbow": Vector3(0.14, 0.08, 0.08),
		"sleeve": Palette.RUST, "band": Forge.GOLD, "rod": Palette.STEEL, "thick": 0.92},
	"Pinion": {"anchor": Vector3(0.66, 0.10, 0.18), "elbow": Vector3(0.12, -0.06, 0.08),
		"sleeve": Forge.RED, "band": Palette.COPPER, "rod": Color("5f6a72"), "thick": 0.80},
	"Semaphore": {"anchor": Vector3(0.68, 0.08, 0.16), "elbow": Vector3(0.16, -0.08, 0.06),
		"sleeve": Palette.COPPER, "band": Forge.GOLD, "rod": Palette.VERDIGRIS, "thick": 0.86},
	"Mirror": {"anchor": Vector3(0.60, -0.22, 0.28), "elbow": Vector3(0.12, -0.06, 0.10),
		"sleeve": Palette.STEEL, "band": Palette.ANCIENT, "rod": Forge.BONE, "thick": 0.84},
	"Spool": {"anchor": Vector3(0.64, -0.02, 0.24), "elbow": Vector3(0.14, -0.07, 0.09),
		"sleeve": Palette.VERDIGRIS, "band": Palette.ARC, "rod": Forge.GOLD, "thick": 0.88},
}

var _mounts: Array[Node3D] = []
var _heads: Array[Node3D] = []
var _levers: Array[Node3D] = []
var _wires: Array[Node3D] = []
var _bases: Array[Node3D] = []
var _fores: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _anchors: Array[Vector3] = []
var _elbow_bias := Vector3.ZERO
var _part: String
var _rest: Vector3
var _held := -1
var _tension := Vector2.ZERO
var _paid := Vector2.ZERO
var _drive := 0.0
var _splice_age := 1.0


func _init(pod: Node3D, kit: Dictionary, events: GameEvents = null, player = null, face_front := false) -> void:
	_part = kit.part
	_rest = kit.at
	var bank := pod.get_node_or_null("CarrierBank") as Node3D
	var host := bank if bank != null else pod
	var head := _head(_part)
	var lever := _lever(_part)
	var wire := _wire() if (_part == "Spool" and events != null) else null
	var spec: Dictionary = ARM_SPECS.get(_part, ARM_SPECS["Ratchet"])
	var anchor_base: Vector3 = spec.anchor
	_elbow_bias = spec.elbow
	var strut := Forge.strut_mesh(spec.sleeve, spec.band, spec.rod, float(spec.thick))
	var joint := Forge.joint_cap_mesh(spec.band, 0.095 * float(spec.thick))
	for side in [-1, 1]:
		var suffix := "_L" if side < 0 else "_R"
		var mount := Node3D.new()
		mount.name = _part + suffix
		host.add_child(mount)
		mount.scale.x = side
		_mounts.append(mount)
		var rotor := Forge.mount(mount, "Rotor", head)
		if face_front:
			rotor.rotation.y = PI
		_heads.append(rotor)
		var arm_lever := Forge.mount(mount, "Lever", lever)
		if HEAD_GLBS.has(_part):
			arm_lever.position.z = -0.06
		_levers.append(arm_lever)
		if wire != null:
			_wires.append(Forge.mount(mount, "Splice", wire))
		var base := Forge.mount(host, "ArmBase" + suffix, strut)
		var fore := Forge.mount(host, "ArmFore" + suffix, strut)
		var cap := Forge.mount(host, "ElbowCap" + suffix, joint)
		var anchor := Vector3(anchor_base.x * side, anchor_base.y, anchor_base.z)
		base.position = anchor
		_bases.append(base)
		_fores.append(fore)
		_elbows.append(cap)
		_anchors.append(anchor)
	if wire != null and events != null and player != null:
		SignalLifetime.listen(pod, events.grapple_fired, _fire.bind(pod, player))
		SignalLifetime.listen(pod, events.grapple_released, _release)
		if player.has_signal("line_spliced"):
			SignalLifetime.listen(pod, player.line_spliced, _splice)
		var line = player.get("kit")
		if line != null and line.hooked:
			_fire(line.anchor, pod, player)
	_update_arms(0.0)


func _fire(anchor: Vector3, pod, player) -> void:
	if not is_instance_valid(pod) or not is_instance_valid(player):
		return
	_held = 1 if (anchor - player.shown_position()).dot((pod as Node3D).global_basis.x) >= 0.0 else 0


func _release() -> void:
	_held = -1
	_splice_age = 1.0


func _splice(_start: Vector3, _end: Vector3) -> void:
	_splice_age = 0.0
	_tension = Vector2.ONE


func reset() -> void:
	_release()
	_tension = Vector2.ZERO
	_paid = Vector2.ZERO
	_drive = 0.0


func _wind(player, line, delta: float) -> void:
	if line == null or not line.hooked:
		_held = -1
	var load := 0.0
	if _held >= 0:
		var slack: float = line.rope - line.anchor.distance_to(player.shown_position())
		load = 1.0 if line.winching else 1.0 - smoothstep(0.1, 1.6, slack) * 0.78
	for index in 2:
		var active := _held == index
		var length: float = line.rope if active else 0.0
		_paid[index] = lerpf(_paid[index], length, 1.0 - exp(-delta * (16.0 if active else 9.0)))
		_tension[index] = lerpf(_tension[index], load if active else 0.0, 1.0 - exp(-delta * (19.0 if active else 5.0)))


func step(delta: float, stroke: Vector2, phase: float, kick: float, deployed: bool, reduced: bool, player = null) -> void:
	var line = player.get("kit") if player != null else null
	if _part == "Spool" and player != null:
		_wind(player, line, delta)
	var hauling: bool = line != null and (line.winching or line.reel_left > 0.0)
	_drive = lerpf(_drive, 1.0 if hauling else 0.0, 1.0 - exp(-delta * 13.0))
	_splice_age += delta
	var motion := 0.18 if reduced else 1.0
	var recoil := maxf(kick, maxf(_drive * 0.82, 0.68 if deployed else 0.0)) * motion
	for index in 2:
		var side := index * 2 - 1
		var offset := _rest
		offset.y += stroke[index] * 0.72
		var head := _heads[index]
		var lever := _levers[index]
		var cycle := sin(phase + index * 2.6) * motion
		match _part:
			"Ratchet":
				offset += Vector3(0.23, 0.32, -0.16) * recoil
				head.rotation.z = cycle * 0.31 + recoil * 2.48
				lever.position.x = 0.28 * recoil
				lever.rotation.z = -0.69 + recoil * 1.26
			"Pinion":
				offset.x += recoil * 0.35
				head.rotation.z = cycle * 0.22 + recoil * 0.86 - 0.21
				lever.rotation.z = -0.54 - recoil * 0.88
			"Semaphore":
				offset.y += 0.29 * recoil
				head.rotation.z = cycle * 0.32 - recoil * (1.42 if index == 0 else 0.58)
				lever.rotation.z = -0.12 - recoil * (0.52 if index == 0 else 1.49)
			"Mirror":
				offset += Vector3(0.38, 0.22, 0.31) * recoil
				head.rotation.z = cycle * 0.09 + recoil * 0.42
				lever.rotation.z = 0.83 - recoil * 1.37
			"Spool":
				var pull := _tension[index] * motion
				offset += Vector3(0.21, 0.31, -0.09) * pull
				head.rotation.z = -_paid[index] * 0.68 * motion + cycle * 0.24 + kick * motion
				lever.rotation.z = -0.81 + pull * 1.63
				if not _wires.is_empty():
					var cross := smoothstep(0.0, 0.1, _splice_age) - smoothstep(0.19, 0.43, _splice_age)
					var wire := _wires[index]
					wire.visible = cross > 0.0
					wire.scale.x = maxf(0.01, 1.0 if reduced else cross)
					wire.position = Vector3(0, -0.12 - offset.y, 0.04 * side)
		offset.x *= side
		_mounts[index].position = offset
	_update_arms(recoil)


func _update_arms(recoil: float) -> void:
	for index in _mounts.size():
		var side := index * 2 - 1
		var base := _bases[index]
		var fore := _fores[index]
		var cap := _elbows[index]
		var wrist := _mounts[index].position
		var anchor := _anchors[index]
		base.position = anchor
		var bias := Vector3(_elbow_bias.x * side, _elbow_bias.y - recoil * 0.06, _elbow_bias.z)
		var knee := anchor.lerp(wrist, 0.48) + bias
		fore.position = knee
		cap.position = knee
		Forge.connect_link(base, knee)
		Forge.connect_link(fore, wrist)


static func _load_head_glb(part: String) -> Mesh:
	var path := String(HEAD_GLBS.get(part, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = null
	if not found.is_empty() and (found[0] as MeshInstance3D).mesh != null:
		var src := (found[0] as MeshInstance3D).mesh as ArrayMesh
		if src != null:
			var dressed := src.duplicate() as ArrayMesh
			for s in dressed.get_surface_count():
				var orig := dressed.surface_get_material(s)
				if orig is StandardMaterial3D:
					var mat := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
					if (dressed.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0:
						mat.vertex_color_use_as_albedo = true
					if mat.resource_name == "outrigger_glow":
						mat.emission_enabled = true
						mat.emission = Palette.ANCIENT if part == "Mirror" else Palette.ARC
						mat.emission_energy_multiplier = FlashGuard.emit(1.85 if part == "Mirror" else 1.65)
					else:
						mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
						mat.roughness = maxf(mat.roughness, 0.48)
						mat.rim_enabled = true
						mat.rim = 0.22
						mat.rim_tint = 0.15
					dressed.surface_set_material(s, mat)
			mesh = dressed
	inst.free()
	return mesh


static func _lever(part: String) -> ArrayMesh:
	var forge := Forge.new()
	match part:
		"Ratchet":
			forge.ridge([Vector4(-0.14, 0, -0.10, 0.048), Vector4(0.46, 0, -0.10, 0.062)], Forge.BONE, 0.044)
			forge.ridge([Vector4(0.30, 0, -0.06, 0.095), Vector4(0.44, 0, -0.06, 0.105)], Forge.EMBER, 0.068)
			forge.boss(Vector3(0.45, 0, -0.01), Vector3(0.060, 0.145, 0.068), Forge.GOLD, 6)
		"Pinion":
			forge.ridge([Vector4(0, 0, -0.09, 0.044), Vector4(0.38, 0.02, -0.07, 0.098),
				Vector4(0.68, 0.10, -0.10, 0.002)], Forge.EMBER, 0.062)
			forge.ridge([Vector4(0.18, -0.04, -0.02, 0.038), Vector4(0.52, -0.024, -0.02, 0.003)], Forge.BONE, 0.030)
		"Semaphore":
			forge.ridge([Vector4(0, 0, -0.08, 0.056), Vector4(0.56, 0, -0.08, 0.032)], Forge.GOLD, 0.038)
			forge.ridge([Vector4(0.40, 0.025, -0.02, 0.092), Vector4(0.62, -0.11, -0.02, 0.012)], Forge.RED, 0.054)
		"Mirror":
			forge.ridge([Vector4(0, 0, -0.10, 0.052), Vector4(0.42, 0.03, -0.12, 0.165),
				Vector4(0.76, 0.02, -0.10, 0.004)], Palette.STEEL, 0.085)
			forge.boss(Vector3(0.42, 0.03, -0.02), Vector3(0.22, 0.088, 0.044), Palette.ANCIENT, 4)
		"Spool":
			forge.ridge([Vector4(0, 0, -0.09, 0.068), Vector4(0.50, 0, -0.07, 0.048)], Forge.GOLD, 0.046)
			forge.ridge([Vector4(0, 0.18, -0.04, 0.028), Vector4(0.50, 0, -0.01, 0.016)], Palette.ARC, 0.020)
			forge.boss(Vector3(0.50, 0, -0.01), Vector3(0.105, 0.105, 0.062), Palette.ARC, 8)
			forge.boss(Vector3(0.50, 0, 0.058), Vector3(0.052, 0.052, 0.018), Forge.INK, 8)
	return forge.finish(true, 0.18, 0.44, 0.85)


static func _wire() -> ArrayMesh:
	var forge := Forge.new()
	forge.ridge([Vector4(0, 0, 0.15, 0.038), Vector4(-0.38, -0.42, 0.43, 0.056),
		Vector4(-0.82, -0.45, 0.54, 0.047), Vector4(-1.3, -0.24, 0.56, 0.012)], Palette.ARC, 0.036)
	forge.boss(Vector3(-1.27, -0.25, 0.57), Vector3(0.097, 0.082, 0.04), Forge.GOLD, 4)
	return forge.finish()


static func _head(part: String) -> Mesh:
	var glb := _load_head_glb(part)
	if glb != null:
		return glb
	var forge := Forge.new()
	match part:
		"Ratchet", "Spool":
			var spool := part == "Spool"
			var tint := Palette.ARC if spool else Forge.GOLD
			forge.boss(Vector3.ZERO, Vector3(0.32, 0.32, 0.14), Forge.INK, 12 if spool else 8)
			forge.boss(Vector3(0, 0, 0.15), Vector3(0.268, 0.268, 0.04), tint)
			forge.boss(Vector3(0, 0, 0.2), Vector3(0.187, 0.187, 0.032), Palette.VERDIGRIS, 8)
			if spool:
				forge.boss(Vector3(0.27, 0.07, 0.27), Vector3(0.107, 0.081, 0.045), Forge.BONE, 4)
			for index in (3 if spool else 6):
				var angle := index * TAU / (3 if spool else 6)
				var radial := Vector2.from_angle(angle)
				var tip := radial.rotated(0.28) * (0.3 if spool else 0.39)
				forge.ridge([Vector4(radial.x * 0.11, radial.y * 0.11, 0.225, 0.035),
					Vector4(tip.x, tip.y, 0.19, 0.073)], Palette.APRICOT if spool else Forge.EMBER, 0.037)
		"Pinion":
			for index in 3:
				forge.ridge([Vector4(0, 0, 0, 0.05), Vector4(0.33, 0.29 - index * 0.193, 0.11, 0.125),
					Vector4(0.68 - index * 0.06, 0.59 - index * 0.36, 0.18, 0.003)], [Forge.BONE, Forge.GOLD, Forge.RED][index], 0.088)
		"Semaphore":
			forge.ridge([Vector4(0, 0, 0, 0.075), Vector4(0.14, 0.59, 0, 0.042)], Forge.BONE, 0.04)
			forge.ridge([Vector4(0.11, 0.48, 0, 0.15), Vector4(0.46, 0.57, 0, 0.106),
				Vector4(0.33, 0.47, 0.04, 0.015)], Palette.ARC, 0.065)
			forge.boss(Vector3(0.14, 0.63, 0.05), Vector3(0.086, 0.086, 0.05), Forge.RED, 6)
		"Mirror":
			forge.ridge([Vector4(-0.1, -0.24, 0, 0.015), Vector4(0.16, 0.14, 0.05, 0.26),
				Vector4(0.39, 0.71, 0, 0.006)], Palette.STEEL, 0.147)
			forge.boss(Vector3(0.18, 0.18, 0.19), Vector3(0.2, 0.31, 0.06), Forge.INK, 4)
			forge.boss(Vector3(0.18, 0.18, 0.26), Vector3(0.11, 0.22, 0.035), Palette.ANCIENT, 4)
	forge.boss(Vector3(0, 0, 0.238), Vector3(0.116, 0.116, 0.052), Forge.INK, 6)
	forge.boss(Vector3(0, 0, 0.295), Vector3(0.078, 0.078, 0.025), Forge.BONE, 6)
	return forge.finish(true, 0.36, 0.44, 0.55)
