# smoke: solo timeout=600s fixed-fps=90 (second half of the 20 late seeds)
extends "res://tests/attack_budget_test.gd"


func _initialize() -> void:
	_test = T.new("attack_budget_late_test")
	super()


func late_seeds() -> Array:
	return range(SEEDS / 2, SEEDS)
