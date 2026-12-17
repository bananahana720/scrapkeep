# The roam record's slice, cut by an ultimate: the case and its checks live in
# warden_radio_band_off_test.gd.
extends "res://tests/warden_radio_band_off_test.gd"


func _cases() -> Array:
	return [["roam-1-2", true]]


func _suite() -> String:
	return "warden_radio_band_off_ultimate_test"
