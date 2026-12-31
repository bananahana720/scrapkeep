# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. The find's card of a part that is told of, behind the first words.


func _parts() -> Array:
	return ["told"]


func _pilots() -> Array:
	return ["Cannon"]
