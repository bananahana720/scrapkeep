# Sable's own gun. The cases and their checks live in shot_force_test.gd.
extends "res://tests/shot_force_test.gd"


func _suite() -> String:
	return "shot_force_sable_test"


func _cases() -> void:
	await _gun(0)
