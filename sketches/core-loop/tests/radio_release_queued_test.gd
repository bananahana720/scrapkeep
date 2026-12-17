# Turning the radio off with a stinger queued: the case and its checks live in
# warden_radio_queued_test.gd.
extends "res://tests/warden_radio_queued_test.gd"


func _cases() -> Array:
	return [_release_keeps_play]


func _suite() -> String:
	return "radio_release_queued_test"
