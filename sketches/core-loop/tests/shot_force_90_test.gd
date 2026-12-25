# Real machines under fire at 90 Hz. The cases and their checks live in shot_force_test.gd.
extends "res://tests/shot_force_test.gd"


func _suite() -> String:
	return "shot_force_90_test"


func _cases() -> void:
	await _boot(0)
	await _machines(90)
	_game.free()
