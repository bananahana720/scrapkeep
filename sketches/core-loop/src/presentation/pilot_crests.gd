extends RefCounted

const Forge := preload("res://src/presentation/pilot_forge.gd")
const Palette := preload("res://src/core/palette.gd")
const FITTINGS := {
	"tarn": {"hinge": Vector3(0.175, 0.118, 0.012), "part": "Ocellus", "flex": 0.24, "gauntlets": true},
	"runner_gunner": {"hinge": Vector3(0.235, 0.015, 0.055), "part": "EarDefender", "flex": 0.12,
		"kit": {"part": "Ratchet", "at": Vector3(0.94, 0.83, 0.22)}},
	"demolitions_caster": {"hinge": Vector3(0.064, 0.106, 0.045), "part": "FlightFeathers", "flex": 0.37,
		"kit": {"part": "Pinion", "at": Vector3(0.93, 0.36, 0.28)}},
	"tally": {"hinge": Vector3(0.167, 0.092, 0.038), "part": "Receiver", "flex": 0.29,
		"kit": {"part": "Semaphore", "at": Vector3(1.27, 0.44, 0.26)}},
	"remembered_cannon": {"hinge": Vector3(0.163, 0.012, 0.081), "part": "Crown", "flex": 0.18,
		"kit": {"part": "Mirror", "at": Vector3(0.86, -0.15, 0.65)}},
	"line_splicer": {"hinge": Vector3(0.17, 0.08, 0.034), "part": "SplitTerminal", "flex": 0.32,
		"kit": {"part": "Spool", "at": Vector3(0.97, 0.13, 0.57)}},
}


# A pilot model with this mark is hand-built, head and shell fittings too: it wears no crest and no outriggers.
const HAND_BUILT_META := "hand_built"


static func hand_built(pilot: Node) -> bool:
	return pilot.has_meta(HAND_BUILT_META)


static func mount(pilot: Node3D, id: String) -> Array[Node3D]:
	var parts: Array[Node3D] = []
	if hand_built(pilot):
		return parts
	var rigs := pilot.find_children("*", "Skeleton3D", true, false)
	var skeleton := rigs.front() as Skeleton3D if not rigs.is_empty() else null
	if skeleton == null or skeleton.find_bone("head") < 0:
		return parts
	var attach := BoneAttachment3D.new()
	attach.name = "SpeciesGear"
	attach.bone_name = "head"
	skeleton.add_child(attach)
	var mount_point := Node3D.new()
	mount_point.name = "HeadFrame"
	mount_point.basis = skeleton.get_bone_global_rest(skeleton.find_bone("head")).basis.inverse()
	attach.add_child(mount_point)
	var row: Dictionary = FITTINGS[id]
	var mesh := _part(row.part)
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = row.part + ("Left" if side < 0.0 else "Right")
		hinge.position = row.hinge * Vector3(side, 1, 1)
		mount_point.add_child(hinge)
		Forge.mount(hinge, "Plate", mesh).scale.x = side
		parts.append(hinge)
	if row.part == "Ocellus":
		Forge.mount(mount_point, "TigerRuff", _ruff())
	return parts


static func _ruff() -> ArrayMesh:
	var forge := Forge.new()
	forge.boss(Vector3(0, -0.011, 0.103), Vector3(0.234, 0.191, 0.108), Forge.EMBER, 14)
	forge.ridge([Vector4(0, 0.178, 0.143, 0.013), Vector4(0, 0.133, 0.223, 0.03),
		Vector4(0, 0.007, 0.226, 0.001)], Forge.INK, 0.013)
	for side in [-1.0, 1.0]:
		forge.ridge([Vector4(0.112 * side, 0.108, 0.09, 0.002), Vector4(0.204 * side, 0.024, 0.085, 0.082),
			Vector4(0.338 * side, 0.049, 0.02, 0.001)], Forge.EMBER, 0.058)
		forge.ridge([Vector4(0.122 * side, -0.043, 0.118, 0.002), Vector4(0.214 * side, -0.067, 0.102, 0.064),
			Vector4(0.348 * side, -0.028, 0.046, 0.001)], Forge.BONE, 0.046)
		forge.ridge([Vector4(0.109 * side, -0.084, 0.119, 0.002), Vector4(0.192 * side, -0.131, 0.092, 0.051),
			Vector4(0.293 * side, -0.118, 0.069, 0.001)], Forge.BONE, 0.041)
		for band in [0.0, 0.079]:
			forge.ridge([Vector4(0.283 * side, 0.05 - band, 0.09, 0.002), Vector4(0.179 * side, 0.028 - band, 0.22, 0.03),
				Vector4(0.034 * side, -0.041 - band, 0.226, 0.001)], Forge.INK, 0.016)
		forge.ridge([Vector4(0.107 * side, 0.176, 0.06, 0.01), Vector4(0.102 * side, 0.1, 0.223, 0.03),
			Vector4(0.055 * side, 0.011, 0.224, 0.001)], Forge.INK, 0.012)
	forge.ridge([Vector4(-0.205, -0.153, 0.072, 0.011), Vector4(0, -0.189, 0.184, 0.042),
		Vector4(0.205, -0.153, 0.072, 0.011)], Forge.RED, 0.029)
	return forge.finish()


static func _part(part: String) -> ArrayMesh:
	var forge := Forge.new()
	match part:
		"Ocellus":
			forge.boss(Vector3(0.045, 0.074, 0), Vector3(0.11, 0.107, 0.052), Forge.INK)
			forge.boss(Vector3(0.045, 0.071, -0.056), Vector3(0.073, 0.07, -0.017), Forge.EMBER)
			forge.boss(Vector3(0.045, 0.062, -0.073), Vector3(0.049, 0.051, -0.011), Palette.APRICOT)
			forge.boss(Vector3(0.045, 0.075, 0.047), Vector3(0.089, 0.086, 0.018), Forge.EMBER)
			forge.boss(Vector3(0.045, 0.071, 0.066), Vector3(0.075, 0.075, 0.013), Forge.INK)
			forge.boss(Vector3(0.047, 0.072, 0.08), Vector3(0.047, 0.041, 0.009), Forge.BONE)
		"EarDefender":
			forge.ridge([Vector4(-0.221, 0.216, 0.021, 0.024), Vector4(-0.067, 0.182, 0.051, 0.042),
				Vector4(0.018, 0.036, 0.061, 0.032)], Forge.GOLD, 0.027)
			forge.boss(Vector3.ZERO, Vector3(0.124, 0.139, 0.079), Forge.INK, 8)
			forge.boss(Vector3(0, 0, 0.081), Vector3(0.099, 0.108, 0.024), Forge.GOLD, 8)
			forge.boss(Vector3(0, 0, 0.11), Vector3(0.055, 0.061, 0.014), Palette.VERDIGRIS, 6)
		"FlightFeathers":
			for index in 3:
				forge.ridge([Vector4(0, -0.077, 0.05, 0.012), Vector4(0.058 + 0.05 * index, 0.115 - 0.033 * index, 0.115, 0.058),
					Vector4(0.098 + 0.097 * index, 0.278 - 0.067 * index, 0.183, 0.002)], [Forge.GOLD, Forge.EMBER, Forge.RED][index], 0.035)
		"Receiver":
			forge.boss(Vector3(0.06, 0.071, 0.0), Vector3(0.14, 0.151, 0.064), Forge.INK)
			forge.boss(Vector3(0.06, 0.071, 0.065), Vector3(0.114, 0.124, 0.017), Palette.COPPER)
			forge.boss(Vector3(0.06, 0.071, 0.083), Vector3(0.074, 0.079, 0.023), Palette.VERDIGRIS)
			forge.ridge([Vector4(0.06, 0.071, 0.115, 0.02), Vector4(0.151, 0.209, 0.101, 0.012)], Forge.BONE, 0.012)
		"Crown":
			forge.ridge([Vector4(-0.09, -0.118, 0.087, 0.031), Vector4(0.097, -0.005, 0.052, 0.081),
				Vector4(0.187, 0.232, -0.046, 0.003)], Palette.STEEL, 0.064)
			forge.boss(Vector3(0.09, 0.004, 0.12), Vector3(0.081, 0.081, 0.028), Forge.INK, 4)
			forge.boss(Vector3(0.09, 0.004, 0.151), Vector3(0.051, 0.051, 0.015), Palette.ANCIENT, 4)
		"SplitTerminal":
			forge.boss(Vector3(0.055, 0.043, 0), Vector3(0.093, 0.11, 0.043), Forge.INK)
			forge.boss(Vector3(0.055, 0.043, 0.047), Vector3(0.069, 0.085, 0.018), Palette.APRICOT)
			forge.ridge([Vector4(-0.16, -0.117, 0.152, 0.016), Vector4(0.087, -0.043, 0.097, 0.033),
				Vector4(0.169, 0.107, 0.04, 0.013)], Palette.ARC, 0.021)
			forge.boss(Vector3(0.169, 0.107, 0.045), Vector3(0.036, 0.047, 0.027), Forge.GOLD, 6)
	return forge.finish()
