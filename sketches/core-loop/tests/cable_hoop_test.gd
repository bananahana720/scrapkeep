extends SceneTree
# guards: src/world/cable_hoop.gd starts_in goes_through
# guards: src/world/contraptions.gd step bite_bodies

# When a cable takes a ball that has no hook on it, and when it lets the rider go (src/world/cable_hoop.gd, contraptions.gd,
# ride_rail.gd). At 60, 90 and 120 Hz, slow to fast:
#   - a ball that goes through the hoop about the way the cable runs is taken, also beside the middle and at 45 degrees;
#   - so is one that falls through it, however steeply, as long as its way on the level is the cable's;
#   - one that comes from the side, from the front, or passes beside the hoop is left alone;
#   - one that stands in the hoop is taken once it is steered along the cable, one that is set down in it at speed only if it
#     goes along the cable; and one that comes through again right after a ride is taken again;
#   - at the end of a ride the next cable goes on with the ball, whichever way it turns, but a rider who let go is left alone;
#   - steering aside or back for half a second lets go; a touch, a wobble and a look round do not.

const T := preload("res://tests/support/t.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const RideRail := preload("res://src/world/ride_rail.gd")

const RATES := [60, 90, 120]
const SPEEDS := [8.0, 14.0, 30.0, 60.0]
const FROM := Vector3(0.0, 3.0, 0.0)
const TO := Vector3(80.0, 9.0, 0.0)
const RADIUS := 5.0
const RUN_UP_M := 12.0
# So much faster down than along: 72 degrees steep.
const FALLS := 3.0

var _t
var _c
var _tick := 1.0 / 90.0


func _initialize() -> void:
	_run.call_deferred()


func _ground(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, lift, z)


func _run() -> void:
	_t = T.new("cable_hoop_test")
	var map = Gorge.new()
	var row: Dictionary = map.contraptions.filter(func(s): return s["kind"] == "cable")[0]
	var first: Dictionary = row.duplicate()
	first.merge({"id": "first", "from": FROM, "to": TO, "radius": RADIUS}, true)
	# Begins where the first one ends and runs off square to it.
	var second: Dictionary = row.duplicate()
	second.merge({"id": "second", "from": TO + Vector3(1.0, -1.0, 0.0), "to": TO + Vector3(1.0, 5.0, 70.0), "radius": RADIUS}, true)
	map.contraptions = [first, second]
	var world := Node3D.new()
	root.add_child(world)
	_c = Contraptions.new()
	world.add_child(_c)
	_c.setup(map, Callable(self, "_ground"), 14.0, 26.0)
	_t.eq("two cables stand", _c.cables.size(), 2)
	for hz: int in RATES:
		_tick = 1.0 / hz
		for speed: float in SPEEDS:
			var at := "%.0f m/s, %d Hz" % [speed, hz]
			for turn: float in [0.0, -45.0, 45.0]:
				for aside: float in [0.0, -0.6, 0.6]:
					_t.check("through the hoop at %.0f degrees, %.1f of the rim aside, %s" % [turn, aside, at], _rolls(turn, aside, speed), "taken")
			for turn: float in [75.0, 90.0, 135.0, 180.0, -90.0, -135.0]:
				_t.check("across the hoop at %.0f degrees, %s" % [turn, at], not _rolls(turn, 0.0, speed), "left alone")
			for aside: float in [-1.2, 1.2]:
				_t.check("beside the hoop, %.1f of the rim aside, %s" % [aside, at], not _rolls(0.0, aside, speed), "left alone")
			for fall: Array in [[0.0, 0.0, true], [45.0, 0.0, true], [90.0, 0.0, false], [180.0, 0.0, false], [0.0, 1.2, false], [0.0, -1.2, false]]:
				var took := _rolls(fall[0], 0.0, speed, speed * FALLS, fall[1])
				_t.check("falling, at %.0f degrees, %.1f of the rim above the middle, %s" % [fall[0], fall[1], at], took == fall[2], "taken" if took else "left alone")
		_stands(hz)
		_starts_at_speed(hz)
		_hands_on(hz)
		_lets_go(hz)
	world.free()
	quit(_t.verdict())


func _step(ball: Vector3, velocity: Vector3, riding := false, held := Vector3.ZERO):
	for fact: Dictionary in _c.step(_tick, ball, velocity, null, riding, false, held):
		if fact["kind"] == "ride":
			return fact["ride"]
	return null


func _rest() -> void:
	_c.reset()
	for cable: Dictionary in _c.cables:
		cable["rest"] = 0.0
	_step(Vector3(0.0, 3.0, 400.0), Vector3.ZERO)


# A ball that is steered straight at a point of the hoop, `turn` degrees off the cable's way, and on past it.
func _rolls(turn: float, aside: float, speed: float, fall := 0.0, above := 0.0) -> bool:
	_rest()
	var way := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn))
	var velocity := way * speed + Vector3.DOWN * fall
	var seconds := RUN_UP_M / speed
	var ball := FROM + Vector3(0.0, RADIUS * above, RADIUS * aside) - velocity * seconds
	for i in ceili(2.0 * seconds / _tick):
		ball += velocity * _tick
		if _step(ball, velocity, false, way) != null:
			return true
	return false


func _stands(hz: int) -> void:
	for held: Array in [[Vector3.RIGHT, true, "along the cable"], [Vector3.BACK, false, "across it"], [Vector3.LEFT, false, "against it"], [Vector3.ZERO, false, "nowhere"]]:
		_rest()
		var took: bool = _step(FROM + Vector3.DOWN, Vector3.ZERO, false, held[0]) != null
		_t.check("a ball that is set down in the hoop and steered %s, %d Hz" % [held[2], hz], took == held[1], "taken" if took else "left alone")


func _starts_at_speed(hz: int) -> void:
	for way: Array in [[Vector3.RIGHT, true, "along the cable"], [Vector3.BACK, false, "across it"], [Vector3.LEFT, false, "against it"]]:
		_rest()
		var took: bool = _step(FROM + Vector3.DOWN, way[0] * 22.0, false, way[0]) != null
		_t.check("a ball that is set down in the hoop at speed %s, %d Hz" % [way[2], hz], took == way[1], "taken" if took else "left alone")
	_rest()
	var rides := 0
	for go in 2:
		_step(FROM - Vector3.RIGHT * 0.2, Vector3.RIGHT * 20.0)
		rides += int(_step(FROM + Vector3.RIGHT * 0.1, Vector3.RIGHT * 20.0) != null)
	_t.eq("a ball that comes through twice in a moment is taken twice, %d Hz" % hz, rides, 2)


# Along the first cable to its end or, with `off`, until the rider lets go beside the second one's hoop.
func _hands_on(hz: int) -> void:
	for off: bool in [false, true]:
		_rest()
		_step(FROM - Vector3.RIGHT * 0.2, Vector3.RIGHT * 30.0)
		var ball := FROM + Vector3.RIGHT * 0.1
		var ride = _step(ball, Vector3.RIGHT * 30.0)
		if not _t.check("the first cable takes the ball, %d Hz" % hz, ride != null):
			return
		while true:
			if off and ball.distance_to(TO) < RADIUS - 1.0:
				ride.let_go()
			var v = ride.step(_tick)
			if v == null:
				break
			ball += v * _tick
			_step(ball, v, true, Vector3.RIGHT)
		var next = null
		for i in hz / 4:
			next = _step(ball, ride.release_velocity(), false, Vector3.RIGHT)
			ball += ride.heading * 1.0 * _tick
			if next != null:
				break
		if off:
			_t.check("a rider who let go before the end is not handed on, %d Hz" % hz, next == null)
		else:
			_t.check("at the end the next cable goes on with the ball, %d Hz" % hz, next != null and next.cable_from.is_equal_approx(_c.cables[1]["from"]))


func _lets_go(hz: int) -> void:
	var side := Vector3.BACK
	var hands := {
		"aside": [true, func(_s: float) -> Array: return [Vector2(1.0, 0.0), side]],
		"back": [true, func(_s: float) -> Array: return [Vector2(0.0, -1.0), Vector3.LEFT]],
		"back for a moment": [false, func(s: float) -> Array: return [Vector2(0.0, -1.0), Vector3.LEFT] if s < 0.2 else [Vector2.ZERO, Vector3.ZERO]],
		"to and fro": [false, func(s: float) -> Array: return [Vector2(1.0, 0.0), side] if fmod(s, 0.4) < 0.2 else [Vector2(0.0, 1.0), Vector3.RIGHT]],
		"forward with the camera turned": [false, func(_s: float) -> Array: return [Vector2(0.0, 1.0), side]],
		"nowhere": [false, func(_s: float) -> Array: return [Vector2.ZERO, Vector3.ZERO]],
	}
	for how: String in hands:
		var ride = RideRail.line("grapple_line", FROM, TO, 20.0, 18.0)
		var left_s := INF
		for i in 2 * hz:
			var hand: Array = hands[how][1].call(i * _tick)
			ride.steer(_tick, hand[0], hand[1])
			if ride.step(_tick) == null:
				left_s = (i + 1) * _tick
				break
		var off: bool = hands[how][0]
		_t.check("steered %s, %d Hz" % [how, hz], absf(left_s - RideRail.ASIDE_S) < 0.05 if off else left_s == INF, "let go after %.2f s" % left_s)
		if off:
			_t.near("steered %s the rider keeps the speed, %d Hz" % [how, hz], Vector2(ride.release_velocity().x, ride.release_velocity().z).length(), ride.release_speed)
