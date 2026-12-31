extends SceneTree
# smoke: fixed-fps=60
# How the ball handles, in a few fixed numbers at 60, 90 and 120 ticks a second: start, coast, turn, brake, jump, boost,
# landing, wall, hook. Each ride is one ball on bare ground. The table says what the numbers are meant to be, and a number
# that has moved is red until somebody says that it was meant. Limits are held elsewhere: input_timeline_test (every key
# answers within a tick), landing_keeps_speed_test, wall_grip_test, steer_at_speed_test.
# PLANT --plant-soft-brake -> [brake from 19 m/s, metres]
# PLANT --plant-lazy-jump -> [jump at 20 m/s, metres far]

const Augments := preload("res://src/movement/augments.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const T := preload("res://tests/support/t.gd")
const Table := preload("res://tests/support/handling_table.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATES := [60, 90, 120]
const SETTLE_S := 0.1
const RIDE_S := 3.0
const LANE_M := 60.0
const FLOOR_M := 2400.0
const AHEAD := Vector3.FORWARD
const W := {"move": Vector2(0, 1)}
const S := {"move": Vector2(0, -1)}
const D := {"move": Vector2(1, 0)}
const WD := {"move": Vector2(1, 1)}
const BRAKE := {"brake_held": true}


# One ball in its own lane. It rolls ahead at `speed`; the keys go down when it has settled.
class Ride:
	var player: PlayerBall
	var source: Intent.Scripted
	var from: Vector3
	var speed: float
	var hold: Dictionary
	var press: Dictionary
	var facts := {}
	var way: Array[Vector3] = []
	var pace: Array[Vector3] = []

	func far(tick: int) -> float:
		var gone := way[tick] - way[0]
		return Vector2(gone.x, gone.z).length()

	func flat(tick: int) -> float:
		return Vector2(pace[tick].x, pace[tick].z).length()

	func first(meets: Callable) -> int:
		for i in range(1, way.size()):
			if meets.call(i):
				return i
		return way.size() - 1


var _table: Table
var _rides := {}
var _rate := -1
var _tick := 0
var _lane := 0


func _initialize() -> void:
	if T.new("handling_numbers_test").refused:
		return
	_table = Table.new("handling_numbers_test")
	_slab(Vector3(FLOOR_M, 4.0, FLOOR_M), Transform3D(Basis(), Vector3(0.0, -2.0, 0.0)))


func _slab(size: Vector3, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_transform = at


func _ride(what: String, speed: float, hold := {}, press := {}, over := 0.0, slope := 0.0) -> Ride:
	var ride := Ride.new()
	_lane += 1
	var lane := Vector3(LANE_M * (_lane % 30 - 15), 0.0, 500.0 * float(_lane / 30.0 >= 1.0))
	var ahead := AHEAD
	if slope != 0.0:
		var tilt := Basis(Vector3.RIGHT, -deg_to_rad(slope))
		lane.y = 200.0
		_slab(Vector3(LANE_M * 0.8, 2.0, 300.0), Transform3D(tilt, lane - tilt.y))
		ahead = tilt * AHEAD
		lane += tilt.y * (Tuning.RADIUS + 0.02)
	else:
		lane.y = Tuning.RADIUS + 0.02 + over
	var events := GameEvents.new()
	root.add_child(events)
	ride.player = PlayerBall.new()
	root.add_child(ride.player)
	var tuning := Tuning.new()
	if T.plant_active("--plant-soft-brake"):
		var feel: FeelTuning = FeelTuning.live()
		feel.brake_resistance *= 0.999
	if T.plant_active("--plant-lazy-jump"):
		tuning.set_mod("jump_speed", 0.97)
	ride.player.setup(tuning, events, lane)
	ride.source = Intent.Scripted.new()
	ride.player.source = ride.source
	ride.player.drive_basis = Basis.IDENTITY
	ride.speed = speed
	ride.from = lane
	ride.hold = hold
	ride.press = press
	ride.player.reset_to(lane, ahead * speed)
	_rides[what] = ride
	return ride


func _set_out() -> void:
	_lane = 0
	_rides.clear()
	var _r := _ride("start", 0.0, W)
	_r = _ride("coast", 25.0)
	_r = _ride("cross", 14.0, D)
	_r = _ride("lean", 25.0, WD)
	_r = _ride("cross fast", 25.0, D)
	_r = _ride("back", 14.0, S)
	_r = _ride("brake", 19.0, BRAKE)
	_r = _ride("brake up 5", 19.0, BRAKE, {}, 0.0, -5.0)
	_r = _ride("brake up 20", 19.0, BRAKE, {}, 0.0, -20.0)
	_r = _ride("brake down 20", 19.0, BRAKE, {}, 0.0, 20.0)
	_r = _ride("jump", 20.0, {"jump_held": true}, {"jump_pressed": true})
	_r = _ride("hop", 20.0, {}, {"jump_pressed": true})
	_r = _ride("boost", 14.0, W, {"boost_pressed": true})
	_r = _ride("boost fast", 28.0, W, {"boost_pressed": true})
	_r = _ride("land", 25.0, {}, {}, 10.0)
	_r = _ride("slam", 25.0, BRAKE, {}, 10.0)
	for degrees: float in [20.0, 45.0, 90.0]:
		_r = _ride("wall %.0f" % degrees, 25.0)
		var turned := Basis(Vector3.UP, deg_to_rad(degrees))
		_slab(Vector3(2.0, 12.0, 40.0), Transform3D(turned, _r.from + AHEAD * 15.0 + turned.x))
	_r = _ride("reel", 20.0, {"harpoon_held": true, "winch_held": true})
	_r.facts["hook"] = _r.from + Vector3(0.0, 16.0, -40.0)
	_r = _ride("swing", 20.0, {"harpoon_held": true})
	_r.facts["hook"] = _r.from + Vector3(15.0, 2.0, 0.0)


func _physics_process(_delta: float) -> bool:
	if _rate < 0 or _tick > roundi((SETTLE_S + RIDE_S) * RATES[_rate]):
		if _rate >= 0:
			_judge(RATES[_rate])
			for ride: Ride in _rides.values():
				ride.player.free()
		_rate += 1
		if _rate >= RATES.size():
			_table.compare()
			quit(_table.t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		_set_out()
		return false
	var settled := roundi(SETTLE_S * RATES[_rate])
	for ride: Ride in _rides.values():
		if _tick == settled:
			ride.source.hold = ride.hold
			ride.source.press = ride.press
			if ride.facts.has("hook"):
				ride.player.grapple_to(ride.facts["hook"])
		if _tick >= settled:
			ride.way.append(ride.player.ball_position())
			ride.pace.append(ride.player.state.velocity)
	_tick += 1
	return false


func _judge(hz: int) -> void:
	var at := func(seconds: float) -> int: return roundi(seconds * hz)
	var turned := func(ride: Ride, tick: int) -> float: return rad_to_deg(Vector2(ride.pace[tick].x, ride.pace[tick].z).angle_to(Vector2(0.0, -1.0)) * -1.0)
	var r: Ride = _rides["start"]
	_note("start: m/s after half a second", hz, r.flat(at.call(0.5)))
	_note("start: metres in two seconds", hz, r.far(at.call(2.0)))
	r = _rides["coast"]
	_note("coast from 25 m/s: m/s after two seconds", hz, r.flat(at.call(2.0)))
	r = _rides["cross"]
	_note("D at 14 m/s: degrees turned in a second", hz, turned.call(r, at.call(1.0)))
	_note("D at 14 m/s: m/s after a second", hz, r.flat(at.call(1.0)))
	r = _rides["cross fast"]
	_note("D at 25 m/s: degrees turned in a second", hz, turned.call(r, at.call(1.0)))
	_note("D at 25 m/s: m/s after a second", hz, r.flat(at.call(1.0)))
	r = _rides["lean"]
	_note("W+D at 25 m/s: degrees turned in a second", hz, turned.call(r, at.call(1.0)))
	r = _rides["back"]
	_note("S at 14 m/s: seconds until it rolls back", hz, float(r.first(func(i: int) -> bool: return r.pace[i].z > 0.0)) / hz)
	for row: Array in [["brake", "brake from 19 m/s, metres"], ["brake up 5", "brake up 5 degrees, metres"],
			["brake up 20", "brake up 20 degrees, metres"], ["brake down 20", "brake down 20 degrees, metres"]]:
		var braked: Ride = _rides[row[0]]
		_note(row[1], hz, braked.far(braked.first(func(i: int) -> bool: return braked.pace[i].length() < 1.0)))
	for row: Array in [["jump", "jump at 20 m/s"], ["hop", "tapped jump at 20 m/s"]]:
		var jumped: Ride = _rides[row[0]]
		var high := 0.0
		for place in jumped.way:
			high = maxf(high, place.y - jumped.from.y)
		var down := jumped.first(func(i: int) -> bool: return i > hz / 5.0 and jumped.way[i].y < jumped.from.y + 0.05)
		_note(row[1] + ", metres high", hz, high)
		_note(row[1] + ", metres far", hz, jumped.far(down))
	for row: Array in [["boost", "boost at 14 m/s"], ["boost fast", "boost at 28 m/s"]]:
		r = _rides[row[0]]
		_note(row[1] + ": m/s after a tenth", hz, r.flat(at.call(0.1)))
		_note(row[1] + ": m/s after a second", hz, r.flat(at.call(1.0)))
	r = _rides["land"]
	_note("landing from 10 m at 25 m/s: m/s half a second later", hz, r.flat(_landed(r) + at.call(0.5)))
	r = _rides["slam"]
	_note("slam from 10 m at 25 m/s: seconds to the ground", hz, float(_landed(r)) / hz)
	_note("slam from 10 m at 25 m/s: m/s half a second later", hz, r.flat(_landed(r) + at.call(0.5)))
	for degrees: int in [20, 45, 90]:
		r = _rides["wall %d" % degrees]
		_note("wall met at %d degrees at 25 m/s: m/s after a second" % degrees, hz, r.flat(at.call(1.0)))
	r = _rides["reel"]
	_note("reeled to a hook 40 m ahead, 16 m up, at 20 m/s: m/s after a second", hz, r.pace[at.call(1.0)].length())
	_note("reeled to a hook 40 m ahead, 16 m up, at 20 m/s: metres in two seconds", hz, r.far(at.call(2.0)))
	r = _rides["swing"]
	_note("round a hook 15 m aside at 20 m/s: degrees turned in a second", hz, turned.call(r, at.call(1.0)))
	_note("round a hook 15 m aside at 20 m/s: m/s after a second", hz, r.pace[at.call(1.0)].length())


func _landed(ride: Ride) -> int:
	return ride.first(func(i: int) -> bool: return ride.way[i].y < Tuning.RADIUS + 0.1)


func _note(what: String, hz: int, value: float) -> void:
	_table.note(what, hz, value)
