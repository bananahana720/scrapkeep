# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. The card of a part really picked up, behind the first words.


func _parts() -> Array:
	return ["found"]


func _pilots() -> Array:
	return ["Cannon"]
