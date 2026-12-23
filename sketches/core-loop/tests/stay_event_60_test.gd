# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"

# A stay whose event is held up, at 60 Hz (support/stay_event_rig.gd).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_event_60_test")
	await _held_up(60)
	g.free()
	quit(t.verdict())
