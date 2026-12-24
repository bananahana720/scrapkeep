# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"

# A stay whose event still runs when the player leaves, at 120 Hz (support/stay_event_rig.gd).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_event_left_120_test")
	await _walked_out(120)
	g.free()
	quit(t.verdict())
