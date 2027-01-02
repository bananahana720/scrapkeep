# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)
# slow: every machine attacks four times; one game for many of them costs less than one for each.
extends "res://tests/support/cancelled_attack.gd"

# guards: src/presentation/audio.gd _warn_threat _hush_layers
# guards: src/combat/enemy.gd _clear_telegraph
# PLANT --plant-mark -> [hooker, killed: no mark stays]
# PLANT --plant-sound -> [hooker, killed: no sound goes on]
#
# Every second machine from the first, each called off in every way.


func _run() -> void:
	await call_off_machines(0)
	quit(t.verdict())
