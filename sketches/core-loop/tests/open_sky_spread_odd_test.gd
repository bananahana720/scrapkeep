extends "res://tests/open_sky_test.gd"
# guards: src/world/catch_net.gd step
# smoke: timeout=355s

# The starts that open_sky_spread_test.gd leaves out, and the one beside the tramway.


func _part() -> Array[String]:
	return ["--spread=1"]
