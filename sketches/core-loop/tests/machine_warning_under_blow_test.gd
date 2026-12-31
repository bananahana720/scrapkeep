# PLANT --plant=beside_loud -> [warn_jaw beside the ball stays 1 dB under the hard blow]
# PLANT --plant=beside_quiet -> [warn_disc beside the ball is no more than 12 dB under the hard blow]
# smoke: timeout=600s
extends "res://tests/warning_under_blow_test.gd"

# The rule of warning_under_blow_test.gd for the machines that warn with a sound of their own: the call's time to the hit,
# level, pitch, whether it is cut to end with the attack, and how long it is listened to.
const MACHINES := {
	"warn_jaw": [1.0, 0.0, 1.0, true, 1.0],
	"warn_disc": [1.1, 0.0, 1.0, true, 1.1],
	"warn_tube": [1.2, 0.0, 1.0, true, 1.2],
	"warn_net": [1.0, 0.0, 1.0, true, 1.0],
	"warn_slab": [1.1, 0.0, 1.0, true, 1.1],
	"warn_ballast": [1.1, 0.0, 1.0, true, 1.1],
	"warn_hook": [1.0, 0.0, 1.0, true, 1.0],
	"warn_lens": [1.4, 0.0, 1.0, true, 1.4],
	"warn_vent": [2.4, 0.0, 1.0, true, 2.4],
	"warn_hammer": [1.4, 0.0, 1.0, true, 1.4],
	"warn_rack": [1.2, 0.0, 1.0, true, 1.2],
}


func _init() -> void:
	_t = T.new("machine_warning_under_blow_test")


func _measure(ball: Vector3, blow: float, _hard: Callable) -> void:
	await _beside_ones(ball + Vector3(6.0, 0.0, 0.0), blow, MACHINES)
