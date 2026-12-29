# smoke: fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"

# A stay whose event still runs when the player leaves, at 90 Hz (support/stay_event_rig.gd).


func _initialize() -> void:
	if T.new("stay_event_left_90_test").refused:
		return
	_run.call_deferred()


func _run() -> void:
	await _start("stay_event_left_90_test")
	await _walked_out(90)
	g.free()
	quit(t.verdict())
