# smoke: fixed-fps=60
# slow: every card stays up for its own seconds before the next one may come
extends "res://tests/first_ten_seconds_test.gd"
# guards: src/ui/radio_dial.gd swell forget drop fold
# guards: src/ui/hud.gd _open_radio
# guards: src/presentation/radio_deck.gd _changed

# The part of first_ten_seconds_test that needs no whole stay in a park: which radio card waits, comes back or is over.
# PLANT --plant-lost -> [the radio's card comes once the place is free]
# PLANT --plant-off -> [the radio turned off clears the card that waits]
# PLANT --plant-fight -> [no radio card comes in a named fight]


func _run() -> void:
	_t.suite = "radio_card_waits_test"
	await _start()
	await _waiting()
	await _left()
	quit(_t.verdict())
