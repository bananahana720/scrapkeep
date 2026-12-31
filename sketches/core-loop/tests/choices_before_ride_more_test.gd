extends "res://tests/support/choice_play.gd"
# smoke: timeout=900s fixed-fps=60

# choices_before_ride_test.gd with the other half of the pilots. The same plants.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _runs("choices_before_ride_more_test", 1)
	quit(_t.verdict())
