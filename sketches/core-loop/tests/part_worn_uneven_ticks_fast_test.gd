# smoke: timeout=360s fixed-fps=60
# At 50 m/s a part flies to the ball on a machine whose pictures last unevenly, with the ball drawn in ticks.
# What is asked is written in part_worn_test.gd.
extends "res://tests/part_worn_test.gd"


func _suite() -> String:
	return "part_worn_uneven_ticks_fast_test"


func _smooth() -> bool:
	return false


func _uneven() -> bool:
	return true


func _speeds() -> Array:
	return [50.0]


func _with_events() -> bool:
	return false
