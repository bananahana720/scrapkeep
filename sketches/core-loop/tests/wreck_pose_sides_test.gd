# guards: src/combat/off_shift.gd _find_rest _folds
# guards: src/combat/resting_pose.gd find under
# slow: each machine is struck in the real park and lies still before it is measured
# What falls flat lies as well on its face as on its back, and on a slope. The checks are in wreck_pose_test.gd.
extends "res://tests/wreck_pose_test.gd"


func _suite() -> String:
	return "wreck_pose_sides_test"


func _parts(heavy: Array) -> void:
	for kind: String in heavy:
		if OffShift.manner_of(kind) == "grounded":
			await _lies_on_both_sides(kind)
	await _on_a_slope()
