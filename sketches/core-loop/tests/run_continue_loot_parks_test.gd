extends "res://tests/run_continue_loot_test.gd"

# The second part of run_continue_loot_test.gd: what the other parks lay out pays once after Continue too.


func _own_name() -> String:
	return "run_continue_loot_parks_test"


func _run() -> void:
	await _c.start(1)
	for stage: int in [2, 3, 5]:
		await _laid_once(stage)
	_c.close()
	quit(_t.verdict())
