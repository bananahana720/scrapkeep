extends "res://tests/net_back_into_park_test.gd"
# smoke: solo timeout=600s
# slow: hundreds of falls of the real ball off the real decks, at 60, 90 and 120 Hz
# guards: src/world/catch_net.gd _look _rank
# guards: src/world/park/landing_places.gd _init

# The second part of net_back_into_park_test.gd: the same rules in the Crown, which has no cliff behind its first gap.
# Planted fault: `-- --plant-no-spared-deck`, as there.


func _parks() -> Array[String]:
	return ["park_crown"]


func _lips() -> Array[String]:
	return []
