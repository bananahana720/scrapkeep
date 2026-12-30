# smoke: fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_event_rig.gd"

# A stay whose event is held up, at 120 Hz (support/stay_event_rig.gd).


func _initialize() -> void:
	t = T.new("stay_event_120_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	await _start("stay_event_120_test")
	await _held_up(120)
	g.free()
	quit(t.verdict())
