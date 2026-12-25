extends "res://tests/support/road_rider.gd"

# The real ball after a machine that runs off (runner.gd): along its road while it is far, straight at it when it is near.
# One that `cuts` leaves the road and rolls to where the machine will be, as a player does who has just seen it cross.

const NEAR_M := 30.0
const AHEAD_S := 0.35

# It looks no farther ahead than this.
const CUT_S := 6.0

var cuts := false
var _last := Vector2.INF


# True once `done` says so. `seconds` is how long it took.
func chase(runner, road: PackedVector2Array, pace: float, limit_s: float, done: Callable) -> bool:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var route := preload("res://src/world/route.gd").new(road)
	seconds = 0.0
	slowest = INF
	stood_s = 0.0
	_last = Vector2.INF
	var stands := 0.0
	while seconds < limit_s:
		if done.call():
			game.player.source.hold = {}
			return true
		var ball := at()
		var prey := Vector2(runner.global_position.x, runner.global_position.z)
		var run := (prey - _last) / tick if _last.is_finite() else Vector2.ZERO
		_last = prey
		var aim := prey + run * minf(AHEAD_S, ball.distance_to(prey) / 40.0)
		if cuts and ball.distance_to(prey) > NEAR_M:
			var meet := 0.0
			for i in 4:
				meet = minf(ball.distance_to(prey + run * meet) / maxf(pace, velocity().length()), CUT_S)
			aim = prey + run * meet
		elif ball.distance_to(prey) > NEAR_M:
			var from := route.project(ball).x
			var to := route.project(prey).x
			aim = route.at(from + clampf(to - from, -1.0, 1.0) * maxf(LOOK_M, velocity().length() * LOOK_S))
		steer(aim, pace)
		await game.get_tree().physics_frame
		seconds += tick
		slowest = minf(slowest, velocity().length())
		stands = stands + tick if velocity().length() < STANDS_MPS else 0.0
		stood_s = maxf(stood_s, stands)
	game.player.source.hold = {}
	return false
