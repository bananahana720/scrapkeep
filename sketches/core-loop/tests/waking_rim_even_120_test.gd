extends "res://tests/waking_rim_even_test.gd"

# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)

# The rim gives a ball back evenly at 120 Hz too, on the first floor. The rule is in waking_rim_even_test.


func _hz() -> int:
	return 120
