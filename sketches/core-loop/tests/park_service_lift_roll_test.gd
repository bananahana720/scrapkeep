extends "res://tests/park_hollow_lift_roll_test.gd"
# smoke: timeout=900s

# The dam's service_lift and a ball at cruise at the PHASES even places of its cycle, across the end of its sink and at the
# fire place, with the reader's controls. park_hollow_lift_roll_test.gd has the method, the readings and the guard.


func _test_name() -> String:
	return "park_service_lift_roll_test"


func _lift() -> Array:
	return ["service_lift", 1, "park_dam", true]


func _aimed_by_a_ride() -> bool:
	return false
