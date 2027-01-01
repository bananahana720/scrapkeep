# smoke: timeout=360s (millisecond cadence sweeps, as in the other half)
extends "res://tests/weapon_envelope_test.gd"
# slow: plays both first keystones of seven pilots, a thousandth of a second at a time
# guards: src/combat/weapon_driver.gd base_dps

# The half of weapon_envelope_test.gd that plays every pilot's first two keystones against their ceilings.


func _initialize() -> void:
	var t := T.new("weapon_keystone_envelope_test")
	_check_depth1_keystone_envelopes(t)
	quit(t.verdict())
