# smoke: timeout=360s (fourteen games are begun, and three takes play to their end)
extends "res://tests/radio_song_end_test.gd"

# radio_song_end_test.gd with the music clock at 90 Hz.


func _rates() -> Array:
	return [90]
