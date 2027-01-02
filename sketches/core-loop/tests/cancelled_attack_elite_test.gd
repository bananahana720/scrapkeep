# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)
# slow: twelve tricks attack three times each.
extends "res://tests/support/cancelled_attack.gd"

# guards: src/presentation/audio.gd _warn_threat _hush_layers
# guards: src/combat/enemy.gd _clear_telegraph
# PLANT --plant-mark -> [arc_fence plated_brute, killed: no mark stays]
# PLANT --plant-sound -> [arc_fence plated_brute, killed: no sound goes on]
#
# Every elite trick, called off.


func _run() -> void:
	await call_off_elites()
	quit(t.verdict())
