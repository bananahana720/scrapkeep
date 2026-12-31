# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. A fight on from the start, and the words in the calm after it.


func _parts() -> Array:
	return ["fight"]


func _pilots() -> Array:
	return ["Cannon"]
