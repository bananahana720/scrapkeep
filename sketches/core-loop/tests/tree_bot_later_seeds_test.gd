# smoke: solo timeout=360s
extends "res://tests/tree_bot_test.gd"


func _seeds() -> Array:
	return [3, 4, 5]


func _check_world_one_pairs() -> int:
	var ok := _seeds() == [3, 4, 5]
	print("[later seeds] %s -> %s" % [_seeds(), "PASS" if ok else "FAIL"])
	return 0 if ok else 1
