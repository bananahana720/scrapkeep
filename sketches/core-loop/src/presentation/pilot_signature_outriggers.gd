extends RefCounted

const Forge := preload("res://src/presentation/pilot_forge.gd")
const Palette := preload("res://src/core/palette.gd")
const GameEvents := preload("res://src/core/game_events.gd")

var _mounts: Array[Node3D] = []
var _heads: Array[Node3D] = []
var _wires: Array[Node3D] = []
var _part: String
var _rest: Vector3
var _held := -1
var _tension := Vector2.ZERO
var _splice_age := 1.0


func _init(pod: Node3D, kit: Dictionary, events: GameEvents, player) -> void:
	_part = kit.part
	_rest = kit.at
	var bank := pod.get_node_or_null("CarrierBank") as Node3D
	var head := _head(_part)
	var wire := _wire() if _part == "Spool" else null
	for side in [-1, 1]:
		var mount := Node3D.new()
		mount.name = _part + ("_L" if side < 0 else "_R")
		(bank if bank != null else pod).add_child(mount)
		mount.scale.x = side
		_mounts.append(mount)
		_heads.append(Forge.mount(mount, "Rotor", head))
		if wire != null:
			_wires.append(Forge.mount(mount, "Splice", wire))
	if wire != null:
		events.grapple_fired.connect(_fire.bind(pod, player))
		events.grapple_released.connect(_release)
		if player.has_signal("line_spliced"):
			player.line_spliced.connect(_splice)


func _fire(anchor: Vector3, pod: Node3D, player) -> void:
	_held = 1 if (anchor - player.shown_position()).dot(pod.global_basis.x) >= 0.0 else 0


func _release() -> void:
	_held = -1


func _splice(_start: Vector3, _end: Vector3) -> void:
	_splice_age = 0.0
	_tension = Vector2.ONE


func reset() -> void:
	_release()
	_splice_age = 1.0
	_tension = Vector2.ZERO


func step(delta: float, stroke: Vector2, phase: float, kick: float, deployed: bool, reduced: bool) -> void:
	_splice_age += delta
	var motion := 0.18 if reduced else 1.0
	var recoil := (kick * kick + (0.55 if deployed else 0.0)) * motion
	for index in 2:
		var side := index * 2 - 1
		var offset := _rest
		offset.y += stroke[index] * 0.72
		var head := _heads[index]
		var cycle := sin(phase + index * 2.6) * motion
		match _part:
			"Ratchet":
				offset.y += 0.24 * recoil
				head.rotation.z = cycle * 0.31 + recoil * 1.47
			"Pinion":
				offset.x += recoil * 0.23
				head.rotation.z = cycle * 0.22 + recoil * 0.96 - 0.21
			"Semaphore":
				head.rotation.z = cycle * 0.39 - recoil * (1.17 if index == 0 else 0.66)
			"Mirror":
				offset += Vector3(0.26, 0.16, 0.31) * recoil
				head.rotation.z = cycle * 0.09 - recoil * 0.73
			"Spool":
				var target := 1.0 if _held == index else 0.0
				_tension[index] = lerpf(_tension[index], target, 1.0 - exp(-delta * (19.0 if target > 0 else 5.0)))
				var pull := _tension[index] * motion
				offset += Vector3(0.14, 0.24, -0.09) * pull
				head.rotation.z = -pull * 3.8 + cycle * 0.24 + recoil
				var cross := smoothstep(0.0, 0.1, _splice_age) - smoothstep(0.19, 0.43, _splice_age)
				var wire := _wires[index]
				wire.visible = cross > 0.0
				wire.scale.x = maxf(0.01, 1.0 if reduced else cross)
				wire.position = Vector3(0, -0.18 - pull * 0.18, 0.04 * side)
		offset.x *= side
		_mounts[index].position = offset


static func _wire() -> ArrayMesh:
	var forge := Forge.new()
	forge.ridge([Vector4(0, 0, 0.15, 0.038), Vector4(-0.38, -0.42, 0.43, 0.056),
		Vector4(-0.82, -0.45, 0.54, 0.047), Vector4(-1.3, -0.24, 0.56, 0.012)], Palette.ARC, 0.036)
	forge.boss(Vector3(-1.27, -0.25, 0.57), Vector3(0.097, 0.082, 0.04), Forge.GOLD, 4)
	return forge.finish()


static func _head(part: String) -> ArrayMesh:
	var forge := Forge.new()
	match part:
		"Ratchet", "Spool":
			var spool := part == "Spool"
			var tint := Palette.ARC if spool else Forge.GOLD
			forge.boss(Vector3.ZERO, Vector3(0.32, 0.32, 0.14), Forge.INK, 12 if spool else 8)
			forge.boss(Vector3(0, 0, 0.15), Vector3(0.268, 0.268, 0.04), tint)
			forge.boss(Vector3(0, 0, 0.2), Vector3(0.187, 0.187, 0.032), Palette.VERDIGRIS, 8)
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
	return forge.finish()
