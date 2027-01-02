extends "res://tests/open_sky_test.gd"
# smoke: solo timeout=355s
# slow: three whole games, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd step

# The starts that open_sky_spread_test.gd leaves out, and the one beside the tramway.


func _part() -> Array[String]:
	return ["--spread=1"]
