# smoke: timeout=480s fixed-fps=90 (every wait is counted in physics frames)
extends "res://tests/support/cancelled_attack.gd"

# Every elite trick, called off.


func _run() -> void:
	await call_off_elites()
	quit(t.verdict())
