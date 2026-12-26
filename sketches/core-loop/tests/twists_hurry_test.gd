# smoke: timeout=360s fixed-fps=90 (full speed, and what is at stake)
extends "res://tests/twists_test.gd"


func _initialize() -> void:
	_t = T.new("twists_hurry_test")
	super()


func parts() -> Array[String]:
	return ["stake", "hurry"]
