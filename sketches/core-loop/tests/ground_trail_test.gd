extends SceneTree

# The ground keeps the ball's track for a while: it is pressed where the ball rolled, fades
# with age, and is gone before the texel square wraps back onto it.

const T := preload("res://tests/support/t.gd")
const RollResponse := preload("res://src/presentation/roll_response.gd")
const GroundTrail := preload("res://src/presentation/ground_trail.gd")

var t := T.new("ground_trail_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_track(hz)
	_air_and_water()
	_untouched()
	quit(t.verdict())


func _roll(at: Vector3, kind: int) -> RollResponse:
	var roll := RollResponse.new()
	roll.kind = kind
	roll.point = at
	roll.contact = true
	roll.imprint = true
	return roll


# Rolls east along z = `z` from x = `from` for `seconds` at 30 m/s.
func _ride(trail: GroundTrail, hz: int, from: float, z: float, seconds: float) -> void:
	for i in roundi(seconds * hz):
		trail.step(1.0 / hz, _roll(Vector3(from + 30.0 * (i + 1) / hz, 0.0, z), RollResponse.SAND))


func _wait(trail: GroundTrail, hz: int, seconds: float) -> void:
	var idle := RollResponse.new()
	for i in roundi(seconds * hz):
		trail.step(1.0 / hz, idle)


func _track(hz: int) -> void:
	var label := "%d Hz " % hz
	var trail := GroundTrail.new()
	_ride(trail, hz, 0.0, 40.0, 2.0)
	var whole := true
	for i in 570:
		whole = whole and trail.pressed_at(Vector2(2.0 + i * 0.1, 40.0)) > 0.95
	t.check(label + "a 30 m/s ride leaves an unbroken track", whole)
	t.check(label + "the track is about a metre wide", trail.pressed_at(Vector2(30.0, 41.2)) == 0.0)
	t.check(label + "the next repeat of the square is clean", trail.pressed_at(Vector2(30.0 + 128.0, 40.0)) == 0.0)
	_wait(trail, hz, 13.0)
	var faded := trail.pressed_at(Vector2(30.0, 40.0))
	t.check(label + "after 14 s the track is faint: %.2f" % faded, faded > 0.02 and faded < 0.75)
	_wait(trail, hz, 7.0)
	t.check(label + "after 21 s it is gone", trail.pressed_at(Vector2(30.0, 40.0)) == 0.0)
	# The time stamp is one byte; an old track must not come back when it comes round.
	_wait(trail, hz, 44.0)
	t.check(label + "a full turn of the clock later it is still gone", trail.pressed_at(Vector2(30.0, 40.0)) == 0.0)
	_ride(trail, hz, 0.0, -300.0, 1.0)
	trail.clear()
	t.check(label + "a new run starts on clean ground", trail.pressed_at(Vector2(15.0, -300.0)) == 0.0)
	trail.free()


func _air_and_water() -> void:
	var trail := GroundTrail.new()
	var flying := _roll(Vector3(5.0, 8.0, 5.0), RollResponse.SAND)
	flying.contact = false
	flying.imprint = false
	trail.step(1.0 / 60.0, flying)
	t.check("a ball in the air marks nothing", trail.pressed_at(Vector2(5.0, 5.0)) == 0.0)
	trail.step(1.0 / 60.0, _roll(Vector3(9.0, 0.0, 9.0), RollResponse.WATER))
	t.check("water keeps no track", trail.pressed_at(Vector2(9.0, 9.0)) == 0.0)
	var concrete := _roll(Vector3(11.0, 0.0, 9.0), RollResponse.METAL)
	concrete.imprint = false
	trail.step(1.0 / 60.0, concrete)
	t.check("a ball fresh from water wets concrete", trail.pressed_at(Vector2(11.0, 9.0)) > 0.95)
	for i in 240:
		trail.step(1.0 / 60.0, flying)
	concrete.point = Vector3(15.0, 0.0, 9.0)
	trail.step(1.0 / 60.0, concrete)
	t.check("a dry ball leaves concrete clean", trail.pressed_at(Vector2(15.0, 9.0)) == 0.0)
	# A jump must not be bridged by a track on the ground under it.
	trail.step(1.0 / 60.0, _roll(Vector3(20.0, 0.0, 20.0), RollResponse.SAND))
	trail.step(1.0 / 60.0, flying)
	trail.step(1.0 / 60.0, _roll(Vector3(22.0, 0.0, 20.0), RollResponse.SAND))
	t.check("the ground under a hop stays clean", trail.pressed_at(Vector2(21.0, 20.0)) == 0.0)
	trail.free()


# Blank texels must belong to no square of the world, or ground the ball never touched is
# worked out as tracked, in the first square and in each repeat of it.
func _untouched() -> void:
	var trail := GroundTrail.new()
	var spots := [Vector2(40.0, 40.0), Vector2(100.0, 7.0), Vector2(1064.0, 40.0), Vector2(-990.0, 40.0)]
	t.check(
		"ground never rolled on holds no track",
		not spots.any(func(spot: Vector2) -> bool: return trail.tracked_at(spot))
	)
	trail.step(1.0 / 60.0, _roll(Vector3(40.0, 0.0, 40.0), RollResponse.BASALT))
	t.check("rock in the first square takes a track", trail.pressed_at(Vector2(40.0, 40.0)) > 0.95)
	t.check("the ground beside it holds none", not trail.tracked_at(Vector2(40.0, 44.0)))
	t.check("nor does the same place in the next square", not trail.tracked_at(Vector2(168.0, 40.0)))
	trail.clear()
	t.check("wiped ground holds none either", not trail.tracked_at(Vector2(40.0, 40.0)))
	trail.free()
