extends RefCounted
## A damped spring solved exactly over any length of time, so a picture every 8 or every 33 milliseconds gives the same swing.
## `gap` is the place minus the goal. After the time: gap = gap * x + speed * y, speed = gap * z + speed * w.


static func over(stiffness: float, damping: float, seconds: float) -> Vector4:
	var half := damping * 0.5
	var fade := exp(-half * seconds)
	var ring := stiffness - half * half
	var level := 1.0
	var turn := seconds
	if ring > 0.0001:
		var beat := sqrt(ring)
		level = cos(beat * seconds)
		turn = sin(beat * seconds) / beat
	elif ring < -0.0001:
		var beat := sqrt(-ring)
		level = cosh(beat * seconds)
		turn = sinh(beat * seconds) / beat
	return Vector4(level + half * turn, turn, -stiffness * turn, level - half * turn) * fade
