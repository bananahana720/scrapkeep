# The slice for a boss's fight music, one flat loop: the case and its checks live in
# warden_radio_take_grid_test.gd.
extends "res://tests/warden_radio_take_grid_test.gd"


func _records() -> Dictionary:
	return {"boss-brindle": true}


func _suite() -> String:
	return "warden_radio_boss_take_grid_test"
