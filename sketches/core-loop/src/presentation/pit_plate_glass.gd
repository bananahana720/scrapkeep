extends RefCounted

# The floor plate of the hoist's cage thins as one piece where it hangs between the lens and the ball. Lying on the
# shaft it is part of the floor, and whole.

const HoopFade := preload("res://src/world/hoop_fade.gd")
const PitHoistRig := preload("res://src/combat/pit_hoist_rig.gd")


static func lay(rig: PitHoistRig) -> void:
	var fills: Array[Vector3] = [Vector3(PitHoistRig.PLATE_R, -0.2, 0.2)]
	HoopFade.attach_drums(rig.plate, fills).lies = rig.plate_lies
