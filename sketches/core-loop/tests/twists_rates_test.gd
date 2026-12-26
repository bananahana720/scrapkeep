# smoke: timeout=360s fixed-fps=90 (the 60 and 120 Hz parts)
extends "res://tests/twists_test.gd"


func _initialize() -> void:
	_t = T.new("twists_rates_test")
	super()


func parts() -> Array[String]:
	return ["60hz", "120hz"]
