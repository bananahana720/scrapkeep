# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
# slow: the crew says its lines at the pace a player reads them, so the test waits as long as the talk lasts
extends "res://tests/opening_line_test.gd"

# Rivet's share of opening_line_test.gd. The find's card of a part that is told of, behind the first words.


func _parts() -> Array:
	return ["told"]


func _pilots() -> Array:
	return ["Rivet"]
