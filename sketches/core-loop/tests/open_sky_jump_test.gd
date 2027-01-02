extends "res://tests/open_sky_test.gd"
# smoke: solo timeout=355s
# slow: three whole games, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd step

# A share of open_sky_test: the first jump without Space, and a deck that the ball passes but never rolled on.


func _part() -> Array[String]:
	return ["--jump"]
