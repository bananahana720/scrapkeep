extends "res://tests/open_sky_test.gd"
# smoke: solo timeout=355s
# slow: three whole games, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd step

# The second part of open_sky_test.gd: a ball that the cliff of the next deck threw back is thrown out of the net from
# many starts beside one another, with the same flight at 60, 90 and 120 Hz. This one flies every other start, and
# open_sky_spread_odd_test.gd those between: together they take too long for one test.


func _part() -> Array[String]:
	return ["--spread=0"]
