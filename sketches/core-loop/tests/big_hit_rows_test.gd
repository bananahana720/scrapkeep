extends "res://tests/big_hit_test.gd"
# guards: src/presentation/great_boss.gd enter_arena

# The part of big_hit_test that only reads the scripts: every machine with a marked blow is known, and none sets its own cost.
# PLANT --plant-own-scale -> [no fight passes its own scale]


func _run() -> void:
	_t.suite = "big_hit_rows_test"
	_check_every_hitter_is_driven()
	_check_no_fight_sets_its_own_cost()
	quit(_t.verdict())
