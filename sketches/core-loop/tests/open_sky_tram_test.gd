extends "res://tests/open_sky_test.gd"
# smoke: solo timeout=355s
# slow: three whole games, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd step

# A share of open_sky_test: the long tram, a ball that passes the landmark's deck or flies back from it, and the sail that
# belongs to this park only.


func _part() -> Array[String]:
	return ["--tram"]
