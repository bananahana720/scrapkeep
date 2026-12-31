extends RefCounted

# The speed lines of the first steps: a triangle the engine cannot fill is an error, so it is left out.

const FirstSteps := preload("res://src/ui/first_steps.gd")
const T := preload("res://tests/support/t.gd")


func run(t: T) -> void:
	var up := Vector2(0.0, 4.0)
	var _ok := t.check("a line near the ball is drawn", FirstSteps.has_area(up, Vector2(60.0, 0.0), -up))
	_ok = t.check("one without length is not", not FirstSteps.has_area(up, Vector2.ZERO, -up))
	var far := Vector2(3.0e9, 3.0e9)
	_ok = t.check("nor one so far off that its corners round onto one place", not FirstSteps.has_area(far + up, far + Vector2(60.0, 0.0), far - up))
	_ok = t.check("nor one at a place that is no number", not FirstSteps.has_area(Vector2(NAN, 0.0) + up, Vector2(NAN, 0.0), Vector2(NAN, 0.0) - up))
