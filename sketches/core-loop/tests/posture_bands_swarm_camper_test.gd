# smoke: bots timeout=900s (8 camper bot runs on stage 3 in child processes, as many at once as memory and cores allow, each cut at RUN_CAP_S)
extends "res://tests/posture_bands_swarm_test.gd"


func _arm_seeds() -> Dictionary:
	return {"camper": CAMPER_SEEDS}


func _suite() -> String:
	return "posture_bands_swarm_camper_test"


func _judge(t, sweep: Dictionary) -> void:
	var fights: Array = sweep["fights"]["camper"]
	print("swarm camper stage %d: %s" % [STAGE, fights])
	t.eq("the camper never breaks it", fights.filter(func(s): return s < RUN_CAP_S).size(), 0)
