# smoke: solo timeout=360s
# slow: 28 starts on the lid, each steered away twice, then whole rolls from the side
extends "res://tests/pit_fight_test.gd"

# A share of pit_fight_test: the balls on the rising lid, at an angle and from the side. It asks for no fixed
# frames: they hide the one start that is known to be slow (KNOWN_SLOW).
