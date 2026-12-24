# smoke: timeout=360s (24 orders and 10 controls, each on a fresh game, about 2 s apiece on an idle PC)
extends "res://tests/contact_orders_all_test.gd"

# The set of contact_orders_all_test with a hazard in it, and the controls that show its comparison
# can see an order-dependent state.
const HAZARD_ORDERS := 24


func _run() -> void:
	var noise := _noise_keys()
	await _run_sets(SETS.slice(SETS_HERE), HAZARD_ORDERS, noise)

	# Planted control: no sort. At least one set must show an order-dependent state.
	var control_hits := 0
	var control_ran := 0
	for set in CONTROL_SETS:
		var result := await _all_orders(set, "bypass", noise)
		control_ran += result["ran"]
		control_hits += result["findings"].size()
		print("control (no sort) %s: %d of %d orders differ; e.g. %s" % ["+".join(set), result["findings"].size(), result["ran"], str(result["findings"][0] if not result["findings"].is_empty() else [])])
	_check("planted control fails the comparison", control_ran > 0 and control_hits > 0, "%d of %d unsorted orders differ" % [control_hits, control_ran])

	# A real, documented dependence the comparison must be able to see.
	var known := await _all_orders(KNOWN_PAIR, "block", noise)
	var named: String = known["findings"][0][1][0] if not known["findings"].is_empty() else "none"
	_check("known dependence seen: pickup then hazard", known["ran"] == 2 and not known["findings"].is_empty() and str(known["findings"][0][1]).contains("run.hp"), "differs in %s" % named.left(80))
	_finish("contact_orders_hazard_test")
