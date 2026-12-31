# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
# slow: the crew says its lines at the pace a player reads them, so the test waits as long as the talk lasts
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. A fight on from the start, and the words in the calm after it.


func _parts() -> Array:
	return ["fight"]


func _pilots() -> Array:
	return ["Cannon"]
