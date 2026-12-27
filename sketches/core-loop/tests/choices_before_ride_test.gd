extends "res://tests/support/choice_play.gd"
# smoke: timeout=900s fixed-fps=60

# The first moments of a park belong to the view and the ball. Every pilot with turns goes through all six parks (the other
# half of the pilots in choices_before_ride_more_test.gd). The tick rate changes with every park, so that each pilot and
# each park is seen at 60, 90 and 120 Hz.
# - The turn is chosen after the boss, before the ride to the next world.
# - No card opens in a park before the player has steered for ten seconds; one park, one choice.
# - The ball leaves a card as fast as it met it, and at the end nothing is owed.
# Plants: --plant-on-landing opens what is owed as soon as the ball is down, --plant-no-ahead never asks before the ride.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _runs("choices_before_ride_test", 0)
	quit(_t.verdict())
