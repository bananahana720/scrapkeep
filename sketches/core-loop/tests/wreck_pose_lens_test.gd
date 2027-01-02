# guards: src/combat/off_shift.gd _settle_in _cast _nearer_ones
# guards: src/combat/near_lens.gd _let_go
# slow: each kind that stays is beaten once in the real park
# Rammed right before the lens, where it is hidden, a machine that stays is drawn again, and only the nearest few cast
# a shadow. The checks are in wreck_pose_test.gd.
# PLANT --plant=lists -> [and all of its body is drawn] (only what the machine still lists is given back).
extends "res://tests/wreck_pose_test.gd"


func _suite() -> String:
	return "wreck_pose_lens_test"


func _parts(heavy: Array) -> void:
	for kind: String in heavy:
		await _drawn_again(kind)
	await _nearest_cast_shadows()
