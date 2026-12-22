extends RefCounted

# Stops the recorded band the way play does: an ultimate's flight. The synth plays the build and the
# band keeps time silently until the flight ends. A recall hands the music back to the band.

const FLIGHT_S := 30.0


static func take_off(game) -> void:
	game.events.ultimate_started.emit("windhover", "", Vector3.ZERO, Vector3.ZERO, FLIGHT_S)


static func recall(game) -> void:
	game.events.ultimate_cancelled.emit("windhover", "recall", true)
