# smoke: solo timeout=1500s fixed-fps=120
extends "res://tests/lamp_warden_last_way_test.gd"

# The rides of lamp_warden_last_way_test with the high tube held open by the player's job: in the first and the last round the
# mark is that tube from the start, and no red lies on the way there either. The two rounds between are the same with the job.


func _title() -> String:
	return "lamp_help_last_way_test"


func _won() -> Array:
	return ["tube_stays_open"]


# In the last round nobody goes over the plate first, so the simple steering can run a ball up against the outside of the tube.
func _goes_on() -> bool:
	return _fight._still < Fight.STILL_S


func _rounds() -> Array:
	return [4, 1]


func _all() -> bool:
	return false
