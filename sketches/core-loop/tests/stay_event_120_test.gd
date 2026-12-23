# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"

# A stay whose event is held up, at 120 Hz (support/stay_event_rig.gd).


func _initialize() -> void:
	_held_up.call_deferred(120)
