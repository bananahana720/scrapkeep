# smoke: solo timeout=360s fixed-fps=90 (50 solo spawns of each pack kind telegraph_timing_pack_test leaves out)
extends "res://tests/telegraph_timing_pack_test.gd"


func _init() -> void:
	_test = T.new("telegraph_timing_pack_rest_test")


func _measured_here(kinds: Array) -> Array:
	return kinds.slice(HALF)
