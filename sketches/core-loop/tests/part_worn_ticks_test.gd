# smoke: timeout=360s fixed-fps=60
# The rides of part_worn_test without frame smoothing, when the ball is drawn in ticks.
# What is asked is written in part_worn_test.gd.
extends "res://tests/part_worn_test.gd"


func _suite() -> String:
	return "part_worn_ticks_test"


func _smooth() -> bool:
	return false


func _with_events() -> bool:
	return false
