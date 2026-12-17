# The miniboss record's slice: the case and its checks live in warden_ultimate_engage_test.gd.
extends "res://tests/warden_ultimate_engage_test.gd"


func _records() -> Array:
	return ["miniboss"]


func _suite() -> String:
	return "warden_ultimate_engage_miniboss_test"
