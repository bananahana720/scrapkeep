extends RefCounted

const Enemy := preload("res://src/combat/enemy.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")

const BANK_RADIUS := 54.0
const LAST_GUARDS := 2
const KNOCK_REACH := 9.5
const ANSWER := 0.65
const ECHO := 0.36
const RELAY := 0.12
const WAIT_FOR_LINE := 0.62
const SLAB_GAP := 0.82
const LONG := 2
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
var alternate := -1
var _age := 0.0
var _reply := -1.0
var _echo := -1.0
var _left := 4
var _predict := false
var _roofs := 0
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
	rig = Rig.new()
	rig.name = "Caisson"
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
	if _reply >= 0.0:
		return "hear_tube"
	if alternate >= 0:
		return "pick_tube"
	return "ride_tube" if lit >= 0 else "knock_caisson"


func mouth(i: int) -> Vector3:
	return ways[i].frame(-ways[i].mouth_m).origin


# Outside the flare a ball can be directly above the target, or caught behind
# the sleeve. Show the open side first so the player can turn back into it.
func approach(i: int, ball: Vector3) -> Vector3:
	var lip := mouth(i)
	var axis: Vector3 = ways[i].first.z
	var depth := (ball - lip).dot(axis)
	var side: float = absf((ball - lip).dot(ways[i].first.x))
	var outside := maxf(smoothstep(9.0, 14.0, side), smoothstep(7.0, 10.0, ball.y - lip.y))
	if depth > 0.0 and not ways[i].contains(ball):
		# A ball that rolled under the flared side must also back out.
		outside = maxf(outside, smoothstep(0.0, 3.0, depth))
	return lip - axis * 16.0 * outside * smoothstep(-11.0, 0.0, depth)


func targets(warden) -> Array:
	match job():
		"knock_caisson": return [{"what": "plate", "at": centre + Vector3.UP}]
		"ride_tube", "pick_tube":
			var choices := [{"what": "short" if alternate >= 0 else "tube", "at": approach(lit, warden.target.shown_position())}]
			if alternate >= 0:
				choices.append({"what": "high", "at": approach(alternate, warden.target.shown_position())})
			return choices
		"ram_warden": return [{"what": "ram", "at": warden.global_position}]
	return []


func offset(warden, delta: float) -> Vector3:
	var look := centre + Vector3.UP * (4.0 if warden.chunks_left() == 1 else 11.0)
	if flying >= 0:
		look = _meet
	elif _left == 1:
		look += Vector3.BACK * 6.0
	elif lit >= 0:
		look += ways[lit].first.z * 6.0
	# At the bottom it waits by the seventh lamp until the last reply.
	if _called and (_left > 1 or lit >= 0) and flying < 0 and riding < 0:
		# The tender comes up beside the route, leaving the line to the mouth clear.
		var p: Vector3 = warden.target.shown_position()
		var side: Vector3 = ways[lit].first.x if lit >= 0 else Vector3.RIGHT
		var stride := ((p - centre) * Vector3(1, 0, 1) + side * 6.0).limit_length(33.0)
		look = centre + stride + Vector3.UP * (11.0 + stride.length_squared() / 80.0)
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
	if _left == 1:
		_clear_bank()
	_age += delta
	rig.drop(delta, warden, _brood)
	_ride(warden, ball)
	_last = ball
	if riding < 0 and flying < 0:
		_floor(warden, ball, speed, delta)
	rig.pose(delta, lit, _age, alternate)
	if not warden.staggered():
		warden.show_guard(0.75 if riding >= 0 else (0.45 if lit >= 0 else 0.0))


func waiting_for_plate() -> bool:
	return _inside and lit < 0 and _reply < 0.0


func _floor(warden, ball: Vector3, speed: float, delta: float) -> void:
	var distance := ball.distance_to(centre)
	var contact := distance < KNOCK_REACH and ball.y < centre.y + 4.5
	if not _inside and contact and speed > 2.0 and lit < 0 and _reply < 0.0 and _left in [4, 1]:
		_reply = ANSWER
		rig.flash = 0.18
		_sound(warden, centre, speed)
		if rig.falls.is_empty():
			_mark(warden, ball)
	_inside = contact or (_inside and distance < KNOCK_REACH + 2.5)
	if _reply >= 0.0:
		_reply -= delta
		if _reply <= 0.0:
			if _left in [2, 3] and _age < WAIT_FOR_LINE and not _on_line(ball, warden.target.planar_velocity()):
				_reply = 0.0
			else:
				_answer(warden, ball)
	elif _echo >= 0.0:
		_echo -= delta
		if _echo <= 0.0:
			_echo = -1.0
			_knock(warden, alternate if alternate >= 0 else lit)
	if distance > 60.0:
		return
	_roof -= delta
	if _roof <= 0.0 and (_left > 1 or lit >= 0) and distance < 43.0:
		_mark(warden, ball)
	if _left > 1 and speed < 7.0:
		_nest += delta
		if _nest >= 1.5 and (_brood == null or _brood.alive().is_empty()):
			_brood = warden.fleet.spawn_guard(ball, ball + Vector3.BACK * 6.0)
			_nest = 0.0
	else:
		_nest = 0.0


# On a glancing hit the bank can turn the roll during the fall. Give it
# a moment if neither short mouth is within four seconds at cruise.
func _on_line(ball: Vector3, speed: Vector3) -> bool:
	var line := (mouth(ahead(ball, speed)) - ball) * Vector3(1, 0, 1)
	return line.length() <= 64.0 and line.dot(speed) >= 0.5 * line.length() * speed.length()


func _mark(warden, ball: Vector3) -> void:
	var at := ball
	if _predict:
		at += warden.target.planar_velocity() * Rig.WARN
	if not rig.loosen(warden.terrain, at):
		return
	if lit >= 0 or _roofs > 0:
		warden.fleet.events().caisson_roof.emit(at + Vector3.UP * 23.0)
	_roofs += 1
	_predict = _left < 4 and not _predict
	_roof = 3.2 if _left == 4 else maxf(SLAB_GAP, 1.1 - 0.12 * _roofs)


func _answer(warden, ball: Vector3) -> void:
	_reply = -1.0
	_age = 0.0
	lit = 0
	if _left == 1:
		lit = LONG
		rig.answer_below(lit)
		_sound(warden, centre + Vector3.DOWN * 4.0, 35.0)
		return
	if _left in [2, 3]:
		lit = ahead(ball, warden.target.planar_velocity())
		alternate = LONG
		var home: Vector3 = mouth(lit) + ways[lit].first.z * 9.0 - Vector3.UP * 6.0
		if _brood == null or _brood.alive().is_empty():
			_brood = warden.fleet.spawn_guard(home, home - ways[lit].first.z * 9.0)
		else:
			_brood.home = home
	_knock(warden, lit)
	_echo = ECHO


func ahead(ball: Vector3, velocity: Vector3) -> int:
	var projected := ball + velocity.normalized() * 40.0
	return 0 if projected.distance_squared_to(mouth(0)) < projected.distance_squared_to(mouth(1)) else 1


func _knock(warden, i: int) -> void:
	rig.kick(i)
	_sound(warden, mouth(i), 35.0)


func _sound(warden, at: Vector3, speed: float) -> void:
	warden.fleet.events().caisson_knock.emit(at, speed)


func _ride(warden, ball: Vector3) -> void:
	if flying >= 0:
		if _age <= 0.55:
			_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1)
		if ball.distance_to(warden.global_position) <= TOUCH and warden.staggered():
			warden.fleet.combat.strike(warden, "ram", warden.target.body().linear_velocity.length())
		elif _age >= WINDOW:
			flying = -1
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
		if riding != lit and riding != alternate:
			riding = -1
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


# Keep the first two guards in scene order, excluding machines that
# can spawn reinforcements between this check and the next tick.
func _clear_bank() -> void:
	var guards := 0
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if not foe is Enemy or not Enemy.is_ordinary_kind(foe.kind) or foe.is_dead():
			continue
		var offset: Vector3 = foe.global_position - centre
		if offset.x * offset.x + offset.z * offset.z > BANK_RADIUS * BANK_RADIUS:
			continue
		if guards >= LAST_GUARDS or foe.kind in ["splitter", "dispatcher"]:
			foe.withdraw()
		else:
			guards += 1


func lose(left: int) -> void:
	_left = left
	if left == 1:
		_clear_bank()
	rig.drain(left)
	lit = -1
	alternate = -1
	riding = -1
	flying = -1
	_age = 0.0
	_echo = -1.0
	_reply = RELAY if left in [2, 3] else -1.0
	_inside = left == 1 and _last.distance_to(centre) < KNOCK_REACH + 2.5
	_roof = 6.0 if left == 4 else 0.72
	_roofs = 0
	_predict = false
