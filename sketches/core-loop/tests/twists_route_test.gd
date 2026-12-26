# smoke: timeout=360s fixed-fps=90 (beside the route, in every park)
extends "res://tests/twists_test.gd"


func _initialize() -> void:
	_t = T.new("twists_route_test")
	super()


func parts() -> Array[String]:
	return ["route"]
