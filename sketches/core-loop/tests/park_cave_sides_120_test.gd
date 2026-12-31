# smoke: fixed-fps=60 timeout=300s (a real ball is rolled 32 times)
extends "res://tests/park_cave_sides_test.gd"

# park_cave_sides_test.gd at 120 physics ticks a second.


func _rates() -> Array:
	return [120]
