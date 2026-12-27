# Real machines under fire at 120 Hz, then the charged shot. The cases and their checks live in shot_force_test.gd.
extends "res://tests/shot_force_test.gd"


func _suite() -> String:
	return "shot_force_120_test"


func _cases() -> void:
	await _boot(0)
	await _machines(120)
	await _charged_shot()
	_game.free()
