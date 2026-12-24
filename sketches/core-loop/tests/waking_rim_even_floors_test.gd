extends "res://tests/waking_rim_even_test.gd"

# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)

# The rim gives a ball back evenly on the second and third floor too. The rule is in waking_rim_even_test.


func _floors() -> Array:
	return [2, 3]
