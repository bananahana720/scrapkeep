extends RefCounted

const Rig := preload("res://src/combat/caisson_rig.gd")

const KNOCK_REACH := 9.5
const ANSWER := 0.65
const ECHO := 0.36
const MOVE := 3.2
const LOST := 10.0
const HELP := 20.0
const TOUCH := 7.5
const WINDOW := 4.5
const STEP_SPEED := 28.0
const SLOW_RIDE := 9.0

var ways := []
var rig: Rig
var centre: Vector3
var lit := -1
var riding := -1
var flying := -1
var _age := 0.0
var _wait := 0.0
var _knocks := 0
var _answers := 0
var _next := 0
var _echo_at := 0.0
var _changed := false
var _roof := 6.0
var _nest := 0.0
var _brood
var _called := false
var _inside := false
var _meet := Vector3.ZERO
var _last := Vector3.INF


static func rows(warden) -> Array:
	if warden.fleet == null or not warden.spec.get("park_landmark", false):
		return []
	return warden.fleet.ctx.terrain.return_courses()


func open(warden, base: Node3D, floor_at: Vector3, tubes: Array) -> void:
	centre = floor_at
	ways = tubes
	_next = posmod(warden.fleet.ctx.run.run_seed, ways.size())
	rig = Rig.new()
	base.add_child(rig)
	rig.build(centre, ways, warden.terrain)
	warden.weight = 0.1
	warden.set_harpoon_anchor(false)
	_meet = centre + Vector3.UP * 10.0


func warning() -> bool:
	return not rig.falls.is_empty()


func job() -> String:
	if not _called:
		return ""
	if riding >= 0 and _age >= SLOW_RIDE:
		return "boost_tube"
	if riding >= 0 or flying >= 0:
		return "ram_warden"
	return "ride_tube" if lit >= 0 else "knock_caisson"


func mouth(i: int) -> Vector3:
	return ways[i].frame(-ways[i].mouth_m).origin


func targets(warden) -> Array:
	match job():
		"knock_caisson": return [{"what": "plate", "at": centre + Vector3.UP}]
		"ride_tube": return [{"what": "tube", "at": mouth(lit)}]
		"ram_warden": return [{"what": "ram", "at": warden.global_position}]
	return []


func offset(warden, delta: float) -> Vector3:
	var look := centre + Vector3.UP * (4.0 if warden.chunks_left() == 1 else 11.0)
	if flying >= 0:
		look = _meet
	elif lit >= 0:
		look += ways[lit].first.z * 6.0
	return warden.global_position.move_toward(look, delta * STEP_SPEED) - warden.home


func step(warden, delta: float) -> void:
	var ball: Vector3 = warden.target.shown_position()
	var speed: float = warden.target.body().linear_velocity.length()
	var gate = warden.spec.get("posture_gate")
	if gate is Callable and gate.is_valid() and gate.call():
		return
	if not _called:
		_called = ball.distance_to(centre) < 72.0
		if not _called:
			return
	_age += delta
	rig.drop(delta, warden, _brood)
	_ride(warden, ball)
	_last = ball
	if riding < 0 and flying < 0:
		_floor(warden, ball, speed, delta)
	rig.pose(delta, lit, _age)
	if not warden.staggered():
		warden.show_guard(0.75 if riding >= 0 else (0.45 if lit >= 0 else 0.0))


func _floor(warden, ball: Vector3, speed: float, delta: float) -> void:
	var distance := ball.distance_to(centre)
	var contact := distance < KNOCK_REACH and ball.y < centre.y + 4.5
	if not _inside and contact and speed > 2.0 and lit < 0:
		_knocks += 1
		_age = 0.0
		_wait = 0.0
		rig.flash = 0.18
		_sound(warden, centre, speed)
		rig.loosen(warden.terrain, ball)
		_roof = 5.0
	_inside = contact or (_inside and distance < KNOCK_REACH + 2.5)
	_wait += delta
	if distance > 75.0:
		return
	_roof -= delta
	if _roof <= 0.0 and distance < 39.0:
		_sound(warden, warden.global_position, 20.0)
		var path: Vector3 = ball - centre + warden.target.planar_velocity() * 0.8
		rig.loosen(warden.terrain, centre + (path * Vector3(1, 0, 1)).limit_length(35.0))
		_roof = 4.0 if warden.chunks_left() <= 2 else 6.0
	if speed < 7.0:
		_nest += delta
		if _nest >= 1.5 and (_brood == null or _brood.alive().is_empty()):
			_brood = warden.fleet.spawn_guard(ball, ball + Vector3.BACK * 6.0)
			_nest = 0.0
	else:
		_nest = 0.0
	if lit < 0 and ((_knocks > 0 and _age >= ANSWER) or _wait >= HELP):
		lit = _next % _count(warden)
		_next += 1
		_echo_at = 0.0
		_age = 0.0
		_changed = false
		_answers = _knocks + 1
		_knocks = 0
	if lit < 0:
		return
	if _answers > 0 and _age >= _echo_at:
		_sound(warden, mouth(lit), 35.0)
		_answers -= 1
		_echo_at += ECHO
		_wait = 0.0
	if not _changed and _count(warden) == 2 and _age >= MOVE:
		lit = 1 - lit
		_changed = true
		_age = 0.0
		_sound(warden, mouth(lit), 35.0)
	if _age >= LOST:
		_reset()


func _count(warden) -> int:
	return ways.size() if warden.chunks_left() == 4 else mini(2, warden.chunks_left())


func _sound(warden, at: Vector3, speed: float) -> void:
	warden.fleet.events().caisson_knock.emit(at, speed)


func _ride(warden, ball: Vector3) -> void:
	if flying >= 0:
		if _age <= 0.55:
			_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1)
		if ball.distance_to(warden.global_position) <= TOUCH and warden.staggered():
			warden.fleet.combat.strike(warden, "ram", warden.target.body().linear_velocity.length())
		elif _age >= WINDOW:
			_reset()
		return
	if riding < 0:
		for i in ways.size():
			if ways[i].contains(ball) and ways[i].locate(ball).x >= 1.0 - ways[i].mouth_m:
				riding = i
				_age = 0.0
				break
	if riding < 0:
		return
	var way = ways[riding]
	var s: float = way.locate(ball).x
	if _last.is_finite() and way.leaves(_last, ball):
		if riding != lit:
			_reset()
			return
		flying = riding
		riding = -1
		_age = 0.0
		_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1)
		warden.open_guard(WINDOW)
	elif s < -way.mouth_m - 1.0 or not way.contains(ball, 2.0):
		riding = -1


# The tender steps into the descending arc. The ball is free to steer past it.
static func landing(origin: Vector3, at: Vector3, velocity: Vector3, bottom: bool) -> Vector3:
	var here := at - origin
	var height := 3.0 if bottom else 13.0
	var reach := 15.0 if bottom else 30.0
	# The bottom rises a metre for every 80 square metres of radial distance.
	# Find where the falling ball reaches the tender above that sloping floor.
	var lo := 0.0
	var hi := 4.0
	for i in 9:
		var t := (hi + lo) * 0.5
		var arc := here + velocity * t - Vector3.UP * 13.0 * t * t
		if arc.y > height + minf(reach * reach, arc.x * arc.x + arc.z * arc.z) / 80.0:
			lo = t
		else:
			hi = t
	var stride := (here + velocity * hi) * Vector3(1, 0, 1)
	stride = stride.limit_length(reach)
	return origin + stride + Vector3.UP * (height + stride.length_squared() / 80.0)


func lose(left: int) -> void:
	rig.drain(left)
	_reset()


func _reset() -> void:
	lit = -1
	riding = -1
	flying = -1
	_age = 0.0
	_wait = 0.0
	_knocks = 0
	_answers = 0
