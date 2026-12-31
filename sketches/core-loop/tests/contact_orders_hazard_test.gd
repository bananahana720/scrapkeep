# smoke: timeout=360s fixed-fps=90 (one picture for each step, as in contact_orders_all_test; 24 fresh games in the real park)
# slow: every one of the 24 orders needs a fresh game in the real park, about 8 s each
extends "res://tests/contact_orders_all_test.gd"

# The 24 orders of a stomp, a kill, a soft ram and a hazard in one physics step. How and why: contact_orders_all_test.


func _initialize() -> void:
	if T.new("contact_orders_hazard_test").refused:
		return
	_suite = "contact_orders_hazard_test"
	_sets = [["stomp", "kill", "soft", "hazard"]]
	_orders = 24
	_groundwork = false
	await _run()
