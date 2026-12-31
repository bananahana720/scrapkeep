# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Sable's share of opening_line_test.gd. A fight that begins under the words.


func _parts() -> Array:
	return ["attack"]


func _pilots() -> Array:
	return ["Sable"]
