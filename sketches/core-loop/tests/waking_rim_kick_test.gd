extends "res://tests/waking_rim_holds_test.gd"

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-not-led-back -> [no ball leaves the hall over the rim]
# PLANT --plant-edge-free -> [no ball leaves the hall over the rim]: a ball that races along the slope behind the lip is let go


func _act() -> String:
	return "kick"


func _prepare() -> void:
	if T.plant_active("--plant-upright-rim") or T.plant_active("--plant-not-led-back"):
		boss.rim.above = INF
	if T.plant_active("--plant-edge-free"):
		boss.rim.racing = INF


# These kicks send the ball round the hall, and it comes down on the slope behind the lip, racing along the edge.
func _hard() -> Array[Vector2]:
	return [Vector2(28.0, 45.0), Vector2(28.0, 55.0)]
