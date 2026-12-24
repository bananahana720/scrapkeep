# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/snap_guard_rig.gd"

# Rams and stomps on a machine that jumps in a step around the contact, at 90 Hz (support/snap_guard_rig.gd).
# PLANT --plant-untold -> [90 Hz ram lobber from 0.00 m more: jumping 0 steps before the contact it is struck once]
# PLANT --plant-flat-side -> [90 Hz ram lobber from 0.00 m more: jumping 0 steps before the contact the ball leaves as usual]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _open("snap_guard_90_test"):
		return
	await _all_strikes(90, [0.0, 0.1, 0.2])
	quit(t.verdict())
