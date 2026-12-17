# A second ultimate started during the first's landing drop. The case and its checks live in
# warden_ultimate_second_test.gd.
extends "res://tests/warden_ultimate_second_test.gd"


func _cases() -> Array:
	return [_second_during_drop]


func _suite() -> String:
	return "warden_ultimate_second_drop_test"
