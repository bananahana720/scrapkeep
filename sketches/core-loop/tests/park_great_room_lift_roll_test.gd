extends "res://tests/park_service_lift_roll_test.gd"
# guards: src/world/contraptions.gd _step_weighed instantiate_landmark _build_lift
# smoke: solo fixed-fps=15 timeout=900s


func _test_name() -> String:
	return "park_great_room_lift_roll_test"


func _lift() -> Array:
	return ["great_room_lift", 4, "park_sinkhole", false]


func _zips_away() -> bool:
	return true
