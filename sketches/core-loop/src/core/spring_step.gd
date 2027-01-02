extends RefCounted

# A damped spring that pulls back to zero, moved on by `h` seconds exactly. One long step ends where many short ones do,
# so 60, 90 and 120 pictures a second show the same swing. With x the place and v the speed before the step:
#   x after = x * m.x + v * m.y        v after = x * m.z + v * m.w


static func over(stiffness: float, damping: float, h: float) -> Vector4:
	var half := damping * 0.5
	var fade := exp(-half * h)
	var gap := stiffness - half * half
	var along: float
	var push: float
	if gap > 0.0001:
		var turn := sqrt(gap)
		along = cos(turn * h)
		push = sin(turn * h) / turn
	elif gap < -0.0001:
		var pull := sqrt(-gap)
		along = cosh(pull * h)
		push = sinh(pull * h) / pull
	else:
		along = 1.0
		push = h
	return Vector4(along + half * push, push, -stiffness * push, along - half * push) * fade
