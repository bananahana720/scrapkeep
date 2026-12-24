# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/snap_guard_rig.gd"

# A machine that jumps in one step beside a ball that rests or rolls away, at every rate (support/snap_guard_rig.gd).
# PLANT --plant-no-guard -> [60 Hz lifted: the resting ball is not thrown]
# PLANT --plant-tells-all -> [60 Hz a ball rolling away strikes nothing and keeps its speed]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _open("snap_guard_test"):
		return
	for hz in [60, 90, 120]:
		await _all_rests(hz)
	quit(t.verdict())
