# smoke: bots timeout=1500s (four full skipper runs of one pilot in child processes at once, stage 1 to the win)
extends "res://tests/bot_six_pilots_test.gd"


func _pilot() -> String:
	return "demolitions_caster"
