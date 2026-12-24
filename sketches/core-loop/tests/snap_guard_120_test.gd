# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/snap_guard_rig.gd"

# Rams and stomps on a machine that jumps in a step around the contact, at 120 Hz (support/snap_guard_rig.gd).
# PLANT --plant-wrong-side -> [120 Hz ram lobber from 0.00 m more: jumping 0 steps before the contact the ball leaves to the right side]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _open("snap_guard_120_test"):
		return
	await _all_strikes(120, [0.0])
	quit(t.verdict())
