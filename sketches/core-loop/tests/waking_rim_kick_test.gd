extends "res://tests/waking_rim_holds_test.gd"

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-not-led-back -> [no ball leaves the hall over the rim]


func _act() -> String:
	return "kick"


func _prepare() -> void:
	if T.plant_active("--plant-upright-rim") or T.plant_active("--plant-not-led-back"):
		boss.rim.above = INF
