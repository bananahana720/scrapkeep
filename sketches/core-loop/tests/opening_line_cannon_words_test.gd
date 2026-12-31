# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. A fight that begins under the words, and a first run lost before them.


func _parts() -> Array:
	return ["attack", "early"]


func _pilots() -> Array:
	return ["Cannon"]
