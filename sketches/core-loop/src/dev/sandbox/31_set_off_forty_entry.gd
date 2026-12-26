extends "res://src/dev/sandbox/30_set_off_entry.gd"

# The same rule with forty machines round the ball.


func _init() -> void:
	super()
	title = "Set them off: forty machines"
	machines.clear()
	for i in 40:
		var ring := 14.0 if i < 16 else 21.0
		var turn := TAU * i / 16.0 if i < 16 else TAU * (i - 16) / 24.0
		machines.append(["lobber" if i % 8 == 3 else "plated_brute" if i % 13 == 5 else "chaser", sin(turn) * ring, -30.0 + cos(turn) * ring])
