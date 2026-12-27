# Patch's own gun. The cases and their checks live in shot_force_test.gd.
extends "res://tests/shot_force_test.gd"


func _suite() -> String:
	return "shot_force_patch_test"


func _cases() -> void:
	await _gun(6)
