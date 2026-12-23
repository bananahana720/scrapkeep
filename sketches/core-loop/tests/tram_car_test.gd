extends SceneTree

# The car that stands wedged on a tram cable (src/world/tram_car.gd):
#   - the second blow of its own beat frees it, says so once and where, and the cable then pulls for a while;
#   - the first blow, another place's beat and a beat that ends early leave it wedged;
#   - without a beat the ball knocks it loose itself, at once and with nothing said, so nobody ever waits;
#   - it stays ahead of any ball that rides behind it, at 60, 90 and 120 Hz;
#   - once the ball is far away it stands in its place again;
#   - planted: a car no faster than the slowest ride is caught.

const TramCar := preload("res://src/world/tram_car.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const T := preload("res://tests/support/t.gd")

const FROM := Vector3(0, 80, -400)
const TO := Vector3(0, 122, -335)
const ROW := {"beat": "halt", "at_m": 42, "size": 2.2, "pulls": 34}
const FAR := Vector3(0, 80, -520)
const RATES := [60, 90, 120]
# The ball takes the cable within this radius of its foot.
const REACH_M := 8.0
const CLEAR_M := 8.0

var _t := T.new("tram_car_test")
var _said: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_beat_frees_it()
	_stays_wedged()
	_ball_frees_it()
	_stays_ahead()
	_comes_back()
	quit(_t.verdict())


func _car(beat = null) -> TramCar:
	var car := TramCar.new()
	root.add_child(car)
	car.setup(FROM, TO, ROW)
	car.listen(beat)
	return car


func _beat() -> DeepBeat:
	var beat := DeepBeat.new()
	_said.clear()
	beat.freed.connect(func(place: String, at: Vector3): _said.append([place, at]))
	return beat


func _pass(car: TramCar, beat, seconds: float, hz := 90, ball := FAR) -> void:
	for k in roundi(seconds * hz):
		if beat != null:
			beat.step(1.0 / hz)
		car.step(1.0 / hz, ball, Vector3.ZERO, false)


func _beat_frees_it() -> void:
	for hz: int in RATES:
		var beat := _beat()
		var car := _car(beat)
		beat.fall("halt", FAR)
		_pass(car, beat, 0.5, hz)
		_t.check("%d Hz: the first blow leaves it wedged" % hz, not car.loose() and car.pull() == 0.0 and _said.is_empty())
		_pass(car, beat, 0.5, hz)
		_t.check("%d Hz: the second blow frees it" % hz, car.loose())
		_t.check("%d Hz: it says so once, at its place" % hz, _said.size() == 1 and _said[0][0] == "halt" and _said[0][1].distance_to(FROM.move_toward(TO, 42.0)) < 1.0, str(_said))
		_t.check("%d Hz: now the cable pulls" % hz, car.pull() == 34.0)
		_pass(car, beat, 4.0, hz)
		_t.check("%d Hz: but not for ever" % hz, car.pull() == 0.0)
		car.free()


func _stays_wedged() -> void:
	var beat := _beat()
	var car := _car(beat)
	beat.fall("elsewhere", FAR)
	_pass(car, beat, 2.5)
	_t.check("another place's beat leaves it wedged", not car.loose())
	beat.fall("halt", FAR)
	_pass(car, beat, 0.5)
	beat.drop()
	_pass(car, beat, 1.0)
	_t.check("a beat that ends early leaves it wedged", not car.loose() and _said.is_empty())
	car.free()


func _ball_frees_it() -> void:
	var beat := _beat()
	var car := _car(beat)
	car.step(1.0 / 90.0, FROM + Vector3(0, 0, -7), Vector3(0, 0, 30), true)
	_t.check("a ball on the cable knocks it loose at once", car.loose() and car.pull() == 0.0 and _said.is_empty())
	beat.fall("halt", FAR)
	_pass(car, beat, 1.0, 90, FROM)
	_t.check("a beat that comes after that frees nothing", _said.is_empty())
	car.free()


func _stays_ahead() -> void:
	for hz: int in RATES:
		for speed: float in [24.0, 40.0, 60.0, 90.0]:
			_t.check("%d Hz, %d m/s: the ball never runs into it" % [hz, speed], _least_gap(hz, speed, true) > CLEAR_M, "%.1f m" % _least_gap(hz, speed, true))
	_t.check("planted: a car that does not run is caught", _least_gap(90, 24.0, false) < CLEAR_M)


func _least_gap(hz: int, speed: float, runs: bool) -> float:
	var car := _car()
	var way := (TO - FROM).normalized()
	var ball := FROM - way * REACH_M
	var least := INF
	while (ball - FROM).dot(way) < FROM.distance_to(TO):
		if runs:
			car.step(1.0 / hz, ball, way * speed, true)
		car._process(0.0)
		least = minf(least, car.where().distance_to(ball))
		ball += way * speed / hz
	car.free()
	return least


func _comes_back() -> void:
	var car := _car()
	car.step(1.0 / 90.0, FROM, Vector3(0, 0, 30), true)
	_pass(car, null, 1.0, 90, Vector3(0, 80, -300))
	_t.check("near by it stays gone", car.loose())
	_pass(car, null, 0.1, 90, Vector3(0, 80, 100))
	_t.check("far away it stands in its place again", not car.loose())
	car.free()
