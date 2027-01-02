# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
# slow: the crew says its lines at the pace a player reads them, so the test waits as long as the talk lasts
extends "res://tests/opening_line_test.gd"

# Cannon's share of opening_line_test.gd. A fight that begins under the words, and a first run lost before them.


func _parts() -> Array:
	return ["attack", "early"]


func _pilots() -> Array:
	return ["Cannon"]
