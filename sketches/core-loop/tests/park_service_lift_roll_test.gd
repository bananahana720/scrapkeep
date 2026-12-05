extends "res://tests/park_hollow_lift_roll_test.gd"
# smoke: timeout=900s


func _test_name() -> String:
	return "park_service_lift_roll_test"


func _lift() -> Array:
	return ["service_lift", 1, "park_dam", false]
