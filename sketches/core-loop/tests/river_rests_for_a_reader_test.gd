# smoke: fixed-fps=60 timeout=60s
extends SceneTree

# The river's pickup time rests while a piece hangs within reach of a ball whose player touches no key. Then it goes on
# from where it was. A pickup that has begun is not broken off, and a key still starts the time again. Behind the arches the
# water has a time of its own, and it rests there too. No park is built.
# PLANT --plant-no-rest -> [60 Hz: beside a piece the river never comes], [60 Hz: the time goes on from where it was], [60 Hz: behind the arches it takes no ball that lies by a piece]
# PLANT --plant-starts-again -> [60 Hz: the time goes on from where it was]
# PLANT --plant-breaks-off -> [60 Hz: a piece it passes does not break the pickup off]
# PLANT --plant-key-unheard -> [60 Hz: a ball its harpoon pulled away from the river is never pushed back], [60 Hz: a ball its winch pulled away from the river is never pushed back]
const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const BEFORE_S := 12.0
const READS_S := 60.0
# The reel of the harpoon, and how fast the ball is when its player lets go.
const REEL_ACCEL := 45.0
const REELED_MPS := 12.0

var t := T.new("river_rests_for_a_reader_test")


class Tuning:
	const RADIUS := 1.0

	func f(_key: String) -> float:
		return 30.0


class Keys:
	var move := Vector2.ZERO
	var brake_held := false
	var harpoon_held := false
	var winch_held := false


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO, "grounded": true, "contact_normal": Vector3.UP}
	var intent := Keys.new()
	var tuning := Tuning.new()
	var pushed := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func held_heading() -> Vector3:
		return Vector3.ZERO

	func add_external_accel(accel: Vector3) -> void:
		pushed += accel


func _initialize() -> void:
	if t.refused:
		return
	for hz: int in RATES:
		_reads(hz)
		_reads_behind(hz)
		_harpoon(hz, "harpoon")
		_harpoon(hz, "winch")
	quit(t.verdict())


func _check(what: String, good: bool, note := "") -> void:
	var _passed := t.check(what, good, note)


func _reads(hz: int) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var exit: Dictionary = park["exit"]
	var ride := DamRide.new(exit, 14.0, null, Vector3.BACK)
	var ball := Ball.new()
	# On the dry yard, before the arches: only the pickup pushes here.
	ball.at = ride.foot + Vector3(0.0, 0.0, DamRide.APRON - 40.0)
	var offers: Array = [{"at": ride.foot + Vector3(0.0, 0.0, DamRide.APRON - 5.0), "facing": Vector3.BACK}]
	var label := "%d Hz: " % hz
	# No time runs before the river has come.
	while ride.still > 0.0:
		var _early := ride.step(1.0 / hz, ball, offers, false)
	_check(label + "the river lets the ball lie at first", _comes_after(ride, ball, offers, hz, BEFORE_S, false) < 0.0)
	var came := _comes_after(ride, ball, offers, hz, READS_S, not T.plant_active("--plant-no-rest"))
	_check(label + "beside a piece the river never comes", came < 0.0, "came after %.1f s" % came)
	if T.plant_active("--plant-starts-again"):
		_touches_a_key(ride, ball, offers, hz)
	var left := _comes_after(ride, ball, offers, hz, ride.pickup * 2.0, false)
	_check(label + "the time goes on from where it was", absf(left - (ride.pickup - BEFORE_S)) < 0.1, "%.2f s of %.1f s left" % [left, ride.pickup - BEFORE_S])
	if T.plant_active("--plant-breaks-off"):
		_touches_a_key(ride, ball, offers, hz)
	_check(label + "a piece it passes does not break the pickup off", _pushed(ride, ball, offers, hz, true))
	_touches_a_key(ride, ball, offers, hz)
	_check(label + "a key breaks it off", not _pushed(ride, ball, offers, hz, false))


# The ball rolled past the arches and lies behind them, once with the brake held and once without a key.
func _reads_behind(hz: int) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var exit: Dictionary = park["exit"]
	var label := "%d Hz: " % hz
	var shops := not T.plant_active("--plant-no-rest")
	var taken := 0
	var takes := 0
	for brakes: bool in [false, true]:
		var ride := DamRide.new(exit, 14.0, null, Vector3.BACK)
		var ball := Ball.new()
		ball.intent.brake_held = brakes
		var arch := ride.foot + Vector3(0.0, 0.0, DamRide.APRON - 5.0)
		var offers: Array = [{"at": arch, "facing": Vector3.BACK}]
		ball.at = arch - Vector3.BACK * 4.0
		while ride.still > 0.0:
			var _early := ride.step(1.0 / hz, ball, offers, false)
		var _before := ride.step(1.0 / hz, ball, offers, false)
		ball.at = arch + Vector3.BACK * 4.0
		for i in roundi(READS_S * hz):
			var _left := ride.step(1.0 / hz, ball, offers, false, shops)
			taken += int(ride.gives >= 0)
		for i in roundi((DamRide.RESTED_S + 0.5) * hz):
			var _left := ride.step(1.0 / hz, ball, offers, false)
			if ride.gives >= 0:
				takes += 1
				break
	_check(label + "behind the arches it takes no ball that lies by a piece", taken == 0, "%d steps" % taken)
	_check(label + "without a piece it takes the ball there", takes == 2, "%d of 2" % takes)


# The river is fetching a resting ball as its player reels it away, a little faster with every step, and lets go.
func _harpoon(hz: int, key: String) -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var exit: Dictionary = park["exit"]
	var ride := DamRide.new(exit, 14.0, null, Vector3.BACK)
	var ball := Ball.new()
	ball.at = ride.foot + Vector3(0.0, 0.0, DamRide.APRON - 40.0)
	var offers: Array = [{"at": ride.foot + Vector3(0.0, 0.0, DamRide.APRON - 5.0), "facing": Vector3.BACK}]
	while ride.still > 0.0:
		var _early := ride.step(1.0 / hz, ball, offers, false)
	var label := "%d Hz: " % hz
	_check(label + "the river fetches the ball before its %s pulls" % key, _comes_after(ride, ball, offers, hz, ride.pickup * 2.0, false) > 0.0)
	ball.intent.set(key + "_held", not T.plant_active("--plant-key-unheard"))
	var speed := 0.0
	while speed < REELED_MPS:
		speed += REEL_ACCEL / hz
		ball.state["velocity"] = Vector3.FORWARD * speed
		var _pulled := _pushed(ride, ball, offers, hz, false)
	ball.intent.set(key + "_held", false)
	var back := 0.0
	for i in hz:
		var _rolls := _pushed(ride, ball, offers, hz, false)
		back = maxf(back, ball.pushed.z)
	_check(label + "a ball its %s pulled away from the river is never pushed back" % key, back < 0.01, "%.1f m/s2" % back)


# The seconds until the river pushes the ball, or -1.0 if it does not within `longest`.
func _comes_after(ride: DamRide, ball: Ball, offers: Array, hz: int, longest: float, shops: bool) -> float:
	for i in roundi(longest * hz):
		if _pushed(ride, ball, offers, hz, shops):
			return float(i + 1) / hz
	return -1.0


func _pushed(ride: DamRide, ball: Ball, offers: Array, hz: int, shops: bool) -> bool:
	ball.pushed = Vector3.ZERO
	var _left := ride.step(1.0 / hz, ball, offers, false, shops)
	return ball.pushed != Vector3.ZERO


func _touches_a_key(ride: DamRide, ball: Ball, offers: Array, hz: int) -> void:
	ball.intent.brake_held = true
	var _came := _pushed(ride, ball, offers, hz, false)
	ball.intent.brake_held = false
