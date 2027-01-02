# smoke: fixed-fps=90 timeout=300s (second half of the machines: those with a cable, and those that no world has)
# slow: every machine has to attack a standing ball and one at two speeds, and each roll is watched for four seconds
# PLANT --plant-slowed -> [hooker takes no speed from a ball at 12 m/s]: every machine halves the ball's speed
extends "res://tests/ball_never_held_test.gd"


func _initialize() -> void:
	t = T.new("ball_never_held_cable_test")
	super()


func _kinds() -> Array:
	return KINDS.keys().filter(_in_second_half)
