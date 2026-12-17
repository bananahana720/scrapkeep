# The miniboss record cut short in the engage's frame and during the pivot bar. The cases and their checks live in
# warden_ultimate_cut_short_test.gd.
extends "res://tests/warden_ultimate_cut_short_test.gd"


func _cases() -> Array:
	return [_cut_short.bind("miniboss", OWN_FRAME), _cut_short.bind("miniboss", DURING_PIVOT)]


func _suite() -> String:
	return "warden_ultimate_cut_short_miniboss_test"
