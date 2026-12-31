# smoke: fixed-fps=60 timeout=360s (the lines follow the game's clock)
extends "res://tests/opening_line_test.gd"

# Sable's share of opening_line_test.gd. The words taken down by a scene, and a first run lost before or under them.


func _parts() -> Array:
	return ["scene", "early", "under"]


func _pilots() -> Array:
	return ["Sable"]
