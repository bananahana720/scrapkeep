# smoke: timeout=480s fixed-fps=90 (every wait is counted in physics frames)
extends "res://tests/support/cancelled_attack.gd"

# The second quarter of the machines, each called off in every way.


func _run() -> void:
	await call_off_machines(1)
	quit(t.verdict())
