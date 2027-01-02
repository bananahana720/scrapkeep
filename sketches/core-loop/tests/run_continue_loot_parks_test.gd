extends "res://tests/run_continue_loot_test.gd"
# slow: the real game starts seven times, for two Continues in each of three parks
# guards: src/build/scrap_field.gd lay_trail note_laid lay_again
# guards: src/build/build.gd _place_rib_caches

# The second part of run_continue_loot_test.gd: what the other parks lay out pays once after Continue too.


func _own_name() -> String:
	return "run_continue_loot_parks_test"


func _run() -> void:
	await _c.start(1)
	for stage: int in [2, 3, 5]:
		await _laid_once(stage)
	_finish()
