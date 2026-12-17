# The miniboss record cut short after the pivot bar. The cases and their checks live in
# warden_ultimate_cut_short_test.gd.
extends "res://tests/warden_ultimate_cut_short_test.gd"


func _cases() -> Array:
	return [_cut_short.bind("miniboss", AFTER_PIVOT)]


func _suite() -> String:
	return "warden_ultimate_cut_late_miniboss_test"
