# smoke: solo timeout=360s
extends "res://tests/tree_bot_test.gd"


func _seeds() -> Array:
	return [3, 4, 5]


func _check_world_one_pairs() -> int:
	return 0
