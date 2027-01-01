# smoke: timeout=360s fixed-fps=90 (both in each park after the first)
extends "res://tests/twists_test.gd"


func _initialize() -> void:
	_t = T.new("twists_parks_test")
	super()


func parts() -> Array[String]:
	return ["park2", "park3", "park4", "park5", "park6"]
