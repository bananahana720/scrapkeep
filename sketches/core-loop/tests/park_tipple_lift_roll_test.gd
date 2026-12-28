extends "res://tests/park_service_lift_roll_test.gd"
# smoke: solo fixed-fps=15 timeout=900s


func _test_name() -> String:
	return "park_tipple_lift_roll_test"


func _lift() -> Array:
	return ["tipple_lift", 3, "park_pit", false]
