# smoke: solo fixed-fps=90 timeout=300s (40 slams through the grate in the powerhouse's roof)
extends "res://tests/grate_slam_test.gd"

# grate_slam_test at 60 and 120 steps a second.


func _rates() -> Array[int]:
	return [60, 120]
