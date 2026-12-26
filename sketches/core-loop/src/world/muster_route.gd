extends RefCounted
# The way a travelling ring will take, worked out a few points at a time before the ring comes down. It chooses what
# SurvivalCount.begin() would choose for the same place and heading.

const SurvivalCount := preload("res://src/world/survival_count.gd")

var place := Vector2.ZERO
var heading := Vector2.DOWN
var way := 0.0
var done := false
# Where the ball was expected to be at the landing when the place was chosen.
var expected := Vector2.ZERO
var _ways: Array = []
var _lap := PackedVector2Array()
var _asked := 0


func _init(form: String, at: Vector2, towards: Vector2) -> void:
	place = at
	heading = towards
	_ways = SurvivalCount.ways(form)
	_next()


# Asks about up to `points` more points of the way.
func step(points: int, fits: Callable) -> void:
	while points > 0 and not done:
		var some := _lap.slice(_asked, _asked + points)
		points -= some.size()
		_asked += some.size()
		if not fits.call(some):
			_next()
		elif _asked >= _lap.size():
			done = true


func finish(fits: Callable) -> void:
	while not done:
		step(_lap.size(), fits)


func _next() -> void:
	way = _ways.pop_front()
	_asked = 0
	_lap = SurvivalCount.course(place, heading, way)
	done = is_zero_approx(way)
