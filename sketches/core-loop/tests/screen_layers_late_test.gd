# smoke: fixed-fps=60 timeout=360s (two parks, from the landing to the choice after the win)
extends "res://tests/screen_layers_test.gd"

# The parks 5 and 6 of screen_layers_test.gd.


func _initialize() -> void:
	_t = T.new("screen_layers_late_test")
	super()


func _parks() -> Array:
	return [5, 6]
