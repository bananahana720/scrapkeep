# smoke: timeout=360s fixed-fps=90 (one picture for each step, as in contact_orders_all_test; 24 fresh games in the real park)
# slow: every one of the 24 orders needs a fresh game in the real park, about 8 s each
extends "res://tests/contact_orders_all_test.gd"

# The 24 orders of two crashes, a kill and a machine's hit in one physics step. How and why: contact_orders_all_test.


func _initialize() -> void:
	if T.new("contact_orders_hit_test").refused:
		return
	_suite = "contact_orders_hit_test"
	_sets = [HIT_SET]
	_orders = 24
	_groundwork = false
	await _run()
