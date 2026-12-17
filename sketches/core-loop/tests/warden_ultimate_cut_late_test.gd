# The stage and the roam record cut short after the pivot bar. The cases and their checks live in
# warden_ultimate_cut_short_test.gd.
extends "res://tests/warden_ultimate_cut_short_test.gd"


func _cases() -> Array:
	return [_cut_short.bind("", AFTER_PIVOT), _cut_short.bind("roam-1-2", AFTER_PIVOT)]


func _suite() -> String:
	return "warden_ultimate_cut_late_test"
