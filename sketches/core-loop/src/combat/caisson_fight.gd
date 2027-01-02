extends RefCounted

const BallStep := preload("res://src/movement/ball_step.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Rig := preload("res://src/combat/caisson_rig.gd")
const Cage := preload("res://src/combat/caisson_cage.gd")
const Phrase := preload("res://src/combat/caisson_phrase.gd")
const ReliefValve := preload("res://src/combat/relief_valve.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Objectives := preload("res://src/core/objectives.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const VALVE_TURNS := "relief_valve"
const VALVE_SHUTS := "relief_valve_shut"
const BANK_BEYOND := 14.0
const LAST_GUARDS := 2
# The longest a ball needs from anywhere on the bowl floor to a lit mouth, however it is turned.
# An attack that only a tube answers may give no less notice than this.
const TO_MOUTH_S := 6.0
# Radius and depth of the bowl the fight was first drawn in, for a caller that asks for that one
# by name. The fight itself only ever takes the layout's `caisson_pit` row.
const DISH := Vector2(40.0, 20.0)
const KNOCK_REACH := 9.5
const ANSWER := 0.65
const ECHO := 0.36
# The blow is heard on its way to the mouth: how far along the seam, and how loud.
const STEPS := [[0.15, 13.0], [0.45, 19.0], [0.75, 26.0]]
# So long after the answer the Warden still hangs by the mouth that gave it.
const BY_MOUTH_S := 1.1
const RELAY := 0.12
const WAIT_FOR_LINE := 0.62
const LONG := 2
# How far beside the ball's line each half of a gate lands.
const GATE_M := 11.0
# No mark's middle lies nearer to a lit mouth than this along the way in, so the last ten metres are always free.
const LAST_RUN_M := Rig.DANGER + Tuning.RADIUS + 10.0
const UNDER_VALVE_M := 5.0
# The air between the ball and the open Warden's picture at which a blow counts. A ball that comes no nearer than BRUSH
# still counts, at its nearest point.
const TOUCH := 0.5
const BRUSH := 1.5
# The way of a fast ball between two ticks is looked at in steps of this length.
const WAY_STEP := 0.25
const WINDOW := 4.5
const STEP_SPEED := 28.0
# No guard stands this near a lit mouth, at about its height.
const CLEAR_MOUTH := 15.0
const CLEAR_RISE := 6.0
# A guard rack's own post and spread reach this much past its middle.
const RACK_REACH := 8.0
# How long before the way out the Warden is asked for: the first moment it can be in the picture.
const EXIT_CUE := 0.3
# How level the bore must run again before the held keys turn with it, so they do not swing about
# on the upright leg.
const KEYS_TURN_LEVEL := 0.35
# With two tubes lit one of them is pointed out. It keeps the mark until the ball is this much nearer to the other.
const POINT_GAIN_M := 24.0
# Two mouths that are close together ask for less: this share of the way between them.
const POINT_GAIN_SHARE := 0.43
# How far ahead of a rolling ball the first choice looks.
const POINT_AHEAD_M := 40.0
# Slower than this towards a mouth, a ball only rolls back down the bank.
const ON_ITS_WAY := 8.0
# While he is open the machines of his bowl start nothing: asked again every tick, this long at a time.
const QUIET_S := 0.2
# So long after a blow that broke him the ball may still lean on him without being told no.
const AFTER_BREAK_S := 0.6

var ways := []
var bowl := Vector2.ZERO
var rig: Rig
var centre: Vector3
var lit := -1
var riding := -1
# The mouth a blow on the plate is running to.
var answering := -1
var flying := -1
var way_out := false
var alternate := -1
# Which of the two lit tubes the mark is on.
var pointed := -1
# Zero lets the mark jump to whichever is nearer, for the proof that it does not.
var point_gain := POINT_GAIN_M
var cage: Cage
# False leaves the marks where they lie, for the proof that they lay in the way.
var clears_open := true
var _warden
var _since_break := INF
var _age := 0.0
var _reply := -1.0
var _echo := -1.0
var _steps := 0
var _echo_below := Vector3.INF
var _below_delay := 0.0
var _left := 4
var phrase := Phrase.new()
# How long the valve has turned.
var _turned := 0.0
var _next_mark := 6.0
var _nest := 0.0
var _brood
var _called := false
var _lamped := false
var _inside := false
var _meet := Vector3.ZERO
var _last := Vector3.INF
# Where he stood at the last tick, and the least air there was since the ball left the tube.
var _stood := Vector3.INF
var _nearest := INF
# False is the keys as they were before the tubes turned them: the ride proof's planted fault.
var turns_keys := true
var _list_in := 0.0
# False leaves guards where they stand: the same proof's plant for the mouths.
var clears_mouths := true
var _keys_way := -1
var _keys_turn := 0.0


# The guide beacon stands in the middle of the bowl, where the plate to strike is. Unmarked it reads
# as the thing to hit. Flow reads the mark as the park is entered. False is the proof's planted fault.
static var hides_beacon := true


static func reset_for_tests() -> void:
	hides_beacon = true


static func mark(warden) -> void:
	if hides_beacon and rows(warden).size() == 3:
		warden.set_meta("hides_beacon", true)


static func rows(warden) -> Array:
	if warden.fleet == null or not warden.spec.get("park_landmark", false):
		return []
	return layout(warden).return_courses()


# The Warden's own ground only knows heights. The layout is read from the park's terrain.
static func layout(warden) -> Variant:
	return warden.fleet.ctx.terrain


# Radius and depth of the bowl the layout draws round `at`; zero where no layout draws one.
static func dish(terrain, at: Vector3) -> Vector2:
	var map = terrain.map() if terrain.has_method("map") else null
	if map == null or not map.has_method("warden_spec") or not map.ok:
		return Vector2.ZERO
	for row: Dictionary in map.park["park_rows"]:
		var size: Array = row["size"]
		if row["stamp"] == "bowl" and Vector2(at.x - row["at"][0], at.z - row["at"][1]).length() < float(size[0]) * 0.5:
			return Vector2(float(size[0]) * 0.5, float(size[1]))
	return Vector2.ZERO


# How much the floor rises for each square metre of distance from the middle.
static func curve_of(round_bowl: Vector2) -> float:
	return round_bowl.y / (round_bowl.x * round_bowl.x)


func open(warden, base: Node3D, floor_at: Vector3, tubes: Array) -> void:
	centre = floor_at
	ways = tubes
	bowl = dish(layout(warden), floor_at)
	rig = Rig.new()
	rig.name = "Caisson"
	base.add_child(rig)
	rig.build(centre, ways, warden.terrain, bowl)
	warden.weight = 0.1
	warden.set_harpoon_anchor(false)
	# Its bar is the pieces alone: the time left to ram is shown on the Warden.
	warden.set_meta("guardless", true)
	SignalLifetime.listen(rig, warden.fleet.events().shot_fired, shot)
	_meet = centre + Vector3.UP * 10.0
	_warden = warden
	cage = Cage.new()
	cage.build(warden, rig)
	warden.spec["is_shut"] = shut
	# Beaten, he stays beside the plate until the player leaves by a gate.
	warden.spec["lies_s"] = INF
	warden.spec["resting_place"] = rig.resting_place


# Whether he is shut, so that a blow on him costs him nothing. It does not say so to the ball that has just broken him.
func shut() -> bool:
	return is_instance_valid(_warden) and not _lies_open() and _since_break > AFTER_BREAK_S


func warning() -> bool:
	return not rig.falls.is_empty()


# Where a side of his cage that flew to `at` lies: on the floor of the bowl and off its bank.
func _bars_lie(at: Vector3) -> Vector3:
	var lies := centre + ((at - centre) * Vector3(1, 0, 1)).limit_length(bowl.x - 9.0)
	var ground: Object = _warden.terrain
	lies.y = ground.call("height", lies.x, lies.z)
	return lies


# The held keys keep their meaning round a bore: how far the travel of a ball in one has been turned,
# or null for a ball in none. Only a ball that came in by the mouth is turned.
func keys_turn(ball: Vector3) -> Variant:
	if _keys_way >= 0 and not ways[_keys_way].contains(ball, 2.0):
		_keys_way = -1
	if _keys_way < 0:
		for i in ways.size():
			if ways[i].contains(ball) and ways[i].locate(ball).x < 1.0:
				_keys_way = i
				_keys_turn = 0.0
				break
	if _keys_way < 0 or not turns_keys:
		return null
	var way = ways[_keys_way]
	var along: Vector3 = way.frame(way.locate(ball).x).basis.z * Vector3(1, 0, 1)
	if along.length() >= KEYS_TURN_LEVEL:
		_keys_turn = (way.first.z * Vector3(1, 0, 1)).signed_angle_to(along, Vector3.UP)
	return _keys_turn


func job() -> String:
	if not _called:
		return ""
	if flying >= 0 or (riding >= 0 and way_out):
		return "ram_warden"
	# The water carries a ball up a lit tube, and the ride is left without a word.
	if riding >= 0 and (riding == lit or riding == alternate):
		return Objectives.IN_TUBE
	if _reply >= 0.0:
		return "hear_tube"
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


# Whose bar is up: nobody's concern far off, no bar at all until the first lamps, then the
# Warden's own.
func plate_claim() -> String:
	if not _called:
		return ""
	return "warden" if _lamped else "wait"


func targets(warden) -> Array:
	match job():
		"knock_caisson": return [{"what": "plate", "at": centre + Vector3.UP}]
		"ride_tube":
			# The lamps alone tell the tubes apart: the marks read the same.
			# Both tubes are lit and either will do, but one mark that stays is easier to follow than one that jumps.
			var tube := pointed if pointed in [lit, alternate] else lit
			var at := approach(tube, warden.target.shown_position())
			# The valve over the way in is a thing to hit, so the mark stands clear of it.
			if valve_turns():
				at += Vector3.DOWN * UNDER_VALVE_M
			return [{"what": "tube", "at": at, "go": true}]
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
		var stride := ((p - centre) * Vector3(1, 0, 1) + side * 6.0).limit_length(bowl.x - 7.0)
		look = centre + stride + Vector3.UP * (11.0 + stride.length_squared() * curve_of(bowl))
	if answering >= 0 and flying < 0 and riding < 0 and (_reply >= 0.0 or _age < BY_MOUTH_S):
		# He goes to the mouth that answers, beside the way in.
		var by: Vector3 = ways[answering].first.z * (bowl.x - 14.0) + ways[answering].first.x * 9.0
		look = centre + by + Vector3.UP * (11.0 + by.length_squared() * curve_of(bowl))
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
	_clear_bank()
	_clear_mouths(delta)
	_list_body(warden, delta)
	rig.keep_clear(warden, ball)
	_age += delta
	rig.drop(delta, warden, _brood)
	_ride(warden, ball, delta)
	_last = ball
	_stood = warden.global_position
	if riding < 0 and flying < 0:
		_floor(warden, ball, speed, delta)
	_clear_way(warden)
	_lamped = _lamped or lit >= 0
	_point_out(ball, warden.target.planar_velocity())
	_since_break += delta
	cage.pose(delta, warden.staggered())
	rig.pose(delta, lit, _age, alternate)
	_turned = _turned + delta if valve_turns() else 0.0
	rig.turn_valves(delta, [lit, alternate] if valve_turns() else [])
	rig.hang(delta, ways, lit, alternate, ball)
	rig.beckon(wants_knock())
	if not warden.staggered():
		warden.show_guard(0.75 if riding >= 0 else (0.45 if lit >= 0 else 0.0))


# The way to the open Warden is free: what was about to fall or to spout there is called off, and no machine of his bowl
# strikes or begins to. It holds from just before the ball leaves the lit tube, so nobody is hit for being early.
func _clear_way(warden) -> void:
	if not clears_open or warden.is_dead() or not (warden.staggered() or (riding >= 0 and way_out)):
		return
	rig.call_off()
	AttackBudget.hold_new(QUIET_S)
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if foe != warden and foe is Enemy and not foe.is_dead() and foe.is_telegraphing() \
				and ((foe.global_position - centre) * Vector3(1, 0, 1)).length() <= bowl.x + BANK_BEYOND:
			foe.break_attack()


# The first choice is the mouth the ball is heading for. From then on the mark moves only for a ball that is clearly at the
# other one and no longer on its way to this one.
func _point_out(ball: Vector3, travel: Vector3) -> void:
	if lit < 0:
		pointed = -1
	elif alternate < 0:
		pointed = lit
	elif pointed not in [lit, alternate]:
		var soon := ball + travel.limit_length(POINT_AHEAD_M)
		pointed = lit if soon.distance_to(mouth(lit)) <= soon.distance_to(mouth(alternate)) else alternate
	elif riding < 0 and flying < 0:
		var other := alternate if pointed == lit else lit
		var gain := minf(point_gain, mouth(other).distance_to(mouth(pointed)) * POINT_GAIN_SHARE)
		var left_behind := ball.distance_to(mouth(other)) + gain < ball.distance_to(mouth(pointed))
		if left_behind and travel.dot((mouth(pointed) - ball).normalized()) < ON_ITS_WAY:
			pointed = other


# The plate is the next thing to hit: at the start, and once more at the bottom.
func wants_knock() -> bool:
	return _left in [4, 1] and lit < 0 and _reply < 0.0


func waiting_for_plate() -> bool:
	return _inside and lit < 0 and _reply < 0.0


func _floor(warden, ball: Vector3, speed: float, delta: float) -> void:
	var distance := ball.distance_to(centre)
	var contact := distance < KNOCK_REACH and ball.y < centre.y + 4.5
	if not _inside and contact and speed > 2.0 and lit < 0 and _reply < 0.0 and _left in [4, 1]:
		_echo = -1.0
		_reply = ANSWER
		answering = LONG if _left == 1 else ahead(ball, warden.target.planar_velocity())
		_steps = 0
		rig.send(answering)
		rig.flash = 0.18
		_sound(warden, centre, speed)
		if rig.falls.is_empty() and (_left == 4 or _age > 1.5):
			rig.loosen(warden.terrain, ball)
	_inside = contact or (_inside and distance < KNOCK_REACH + 2.5)
	if _reply >= 0.0:
		_reply -= delta
		if answering >= 0 and _steps < STEPS.size() and rig.travelled(answering) >= STEPS[_steps][0]:
			_sound(warden, rig.on_seam(answering, STEPS[_steps][0]), STEPS[_steps][1])
			_steps += 1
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
	# An immediate ram can start the last answer during the two return knocks.
	if _echo_below.is_finite():
		_below_delay -= delta
		if _below_delay <= 0.0:
			_sound(warden, _echo_below, 22.0)
			_echo_below = Vector3.INF
	if distance > 60.0:
		return
	_next_mark -= delta
	if _next_mark <= 0.0 and distance < 47.0 and (_left < 4 or lit >= 0) and not (clears_open and warden.staggered()):
		_mark(warden, ball)
	if _left > 1 and speed < 7.0:
		_nest += delta
		if _nest >= 1.5 and (_brood == null or _brood.alive().is_empty()) \
				and not _lit_mouth_near(ball, CLEAR_MOUTH + RACK_REACH).is_finite():
			_brood = warden.fleet.spawn_guard(ball, ball + Vector3.BACK * 6.0)
			_nest = 0.0
	else:
		_nest = 0.0


# On a glancing hit the bank can turn the roll during the fall. Give it
# a moment if neither short mouth is within four seconds at cruise.
func _on_line(ball: Vector3, speed: Vector3) -> bool:
	var line := (mouth(ahead(ball, speed)) - ball) * Vector3(1, 0, 1)
	return line.length() <= 64.0 and line.dot(speed) >= 0.5 * line.length() * speed.length()


# The next call of the phrase. It waits until the marks it needs have room.
func _mark(warden, ball: Vector3) -> void:
	var travel: Vector3 = warden.target.planar_velocity()
	var what := phrase.now(_left)
	var aim := _in_bowl(ball + (travel.limit_length(18.0) * Rig.WARN if travel.length() >= 5.0 else Vector3.ZERO))
	if what == Phrase.VENT and _left == 4 and lit >= 0:
		aim = _in_bowl(centre + ways[lit].first.z * 24.0)
	if what == Phrase.GATE:
		if not rig.falls.is_empty():
			return
		var ahead_of: Vector3 = travel.normalized() if travel.length() >= 5.0 else ways[maxi(lit, 0)].first.z
		for side: float in [-1.0, 1.0]:
			var post := _in_bowl(aim + ahead_of.cross(Vector3.UP) * side * GATE_M)
			if ((post - aim) * Vector3(1, 0, 1)).length() > Rig.DANGER + 1.0:
				var _marked := _roof(post)
	elif what == Phrase.ROOF:
		if not _roof(aim):
			return
	else:
		if not rig.loosen(warden.terrain, aim, true):
			return
		var at: Vector3 = rig.falls.back().ring.center
		_events().world_fact.emit("caisson_vent", at)
		if what == Phrase.BOTH:
			# Two distinct places, even if the ball stopped after landing.
			var other := _in_bowl(ball)
			if ((ball - aim) * Vector3(1, 0, 1)).length() < 18.0:
				other = aim + ((centre - aim).normalized() if aim != centre else Vector3.BACK) * 19.0
			if _roof(other) and lit < 0 and _age < 1.5:
				_sound(warden, at, 22.0)
				_echo_below = rig.falls.back().ring.center
				_below_delay = ECHO
	if not phrase.calling() and lit >= 0:
		_events().world_fact.emit(VALVE_TURNS, rig.valves[lit].at())
	_next_mark = phrase.done(_left)


func _events() -> GameEvents:
	var said: GameEvents = _warden.fleet.events()
	return said


func _roof(at: Vector3) -> bool:
	if not rig.loosen(_warden.terrain, at):
		return false
	var over: Vector3 = rig.falls.back().ring.center
	_warden.fleet.events().caisson_roof.emit(over + Vector3.UP * 23.0)
	return true


# Inside the rim, and never on the last run into a lit mouth: whoever has got that far gets in.
func _in_bowl(at: Vector3) -> Vector3:
	var place := centre + ((at - centre) * Vector3(1, 0, 1)).limit_length(bowl.x - 4.0)
	for i: int in [lit, alternate]:
		if i < 0:
			continue
		var along: Vector3 = ways[i].first.z
		var into := along.slide(Vector3.UP).normalized()
		var short := (mouth(i) - place) * Vector3(1, 0, 1)
		var beside := (short - into * short.dot(into)).length()
		if beside < LAST_RUN_M:
			place -= into * maxf(0.0, LAST_RUN_M - short.dot(into))
	return place


# The valve over a lit mouth turns while he calls and until what he called has come down, but not while he lies open.
func valve_turns() -> bool:
	return lit >= 0 and flying < 0 and not _lies_open() and (phrase.calling() or not rig.falls.is_empty())


# The turning valve nearest to `ball` and how long it has turned, or an empty dictionary.
func hanging(ball: Vector3) -> Dictionary:
	if _turned <= 0.0 or lit < 0:
		return {}
	var at := rig.valves[lit].at()
	if alternate >= 0 and rig.valves[alternate].at().distance_to(ball) < at.distance_to(ball):
		at = rig.valves[alternate].at()
	return {"at": at, "age": _turned}


func _lies_open() -> bool:
	return _warden.staggered()


# A player's shot from one point to another. One that hits a turning valve shuts it.
func shot(weapon: String, from: Vector3, to: Vector3) -> void:
	if not valve_turns():
		return
	for i: int in [lit, alternate]:
		if i >= 0 and rig.valves[i].struck(from, to, weapon):
			_next_mark = phrase.hush(_left)
			rig.call_off()
			rig.valves[i].shut()
			_events().world_fact.emit(VALVE_SHUTS, rig.valves[i].at())
			return


# The next blow that comes where the ball will be, and how far its mark has filled. Empty while none does.
func coming_blow() -> Dictionary:
	var next := {}
	var target: Object = _warden.target
	var ball: Vector3 = target.call("shown_position")
	var run: Vector3 = target.call("planar_velocity")
	var soonest := INF
	for fall: Dictionary in rig.falls:
		var left: float = Rig.WARN - fall.age
		var at: Vector3 = fall.ring.center
		if left < soonest and (ball + run * left - at).slide(Vector3.UP).length() < Rig.DANGER:
			soonest = left
			next = {"at": at, "share": clampf(fall.age / Rig.WARN, 0.0, 1.0)}
	return next


func _answer(warden, ball: Vector3) -> void:
	_reply = -1.0
	_age = 0.0
	lit = answering if answering >= 0 else ahead(ball, warden.target.planar_velocity())
	phrase.begin()
	if _left == 4:
		_next_mark = 0.80
	if _left == 1:
		lit = LONG
		rig.answer_below(lit)
		_sound(warden, centre + Vector3.DOWN * 4.0, 35.0)
		return
	if _left in [2, 3]:
		alternate = LONG
		var home := _guard_post(warden.terrain, lit)
		if _brood == null or _brood.alive().is_empty():
			_brood = warden.fleet.spawn_guard(home, home)
		else:
			_brood.home = home
		rig.send(lit)
		rig.send(alternate)
	_knock(warden, lit)
	_echo = ECHO


func ahead(ball: Vector3, velocity: Vector3) -> int:
	var projected := ball + velocity.normalized() * 40.0
	return 0 if projected.distance_squared_to(mouth(0)) < projected.distance_squared_to(mouth(1)) else 1


# How much of the time to ram is left, 1 to 0; below zero while there is none.
func open_share() -> float:
	return clampf(1.0 - _age / WINDOW, 0.0, 1.0) if flying >= 0 else -1.0


func _knock(warden, i: int) -> void:
	rig.kick(i)
	_sound(warden, mouth(i), 35.0)


func _sound(warden, at: Vector3, speed: float) -> void:
	warden.fleet.events().caisson_knock.emit(at, speed)


func _ride(warden, ball: Vector3, delta: float) -> void:
	if flying >= 0:
		if _age <= 0.55:
			_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1, curve_of(bowl))
		if touched(warden, _last, ball, _stood, delta) and warden.staggered():
			warden.fleet.combat.strike(warden, "ram", warden.target.body().linear_velocity.length())
		elif _age >= WINDOW:
			# A miss: the same answer calls again, lamps and knocks.
			flying = -1
			_age = 0.0
			_knock(warden, lit)
			_echo = ECHO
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
	var along: float = warden.target.body().linear_velocity.dot(way.frame(s).basis.z)
	way_out = (riding == lit or riding == alternate) and along > 0.0 and way.total - s <= along * EXIT_CUE
	if _last.is_finite() and way.leaves(_last, ball):
		if riding != lit and riding != alternate:
			riding = -1
			return
		flying = riding
		riding = -1
		phrase.begin()
		_nearest = INF
		_age = 0.0
		_meet = landing(centre, ball, warden.target.body().linear_velocity, warden.chunks_left() == 1, curve_of(bowl))
		warden.open_guard(WINDOW)
		# He calls from where he is, so the ear finds him as the ball comes out.
		_sound(warden, warden.global_position, 35.0)
	elif s < -way.mouth_m - 1.0 or not way.contains(ball, 2.0):
		riding = -1


# Whether the ball meets him on its way from `from` to `ball`. He moves too, so the way is laid from where he stood.
func touched(warden, from: Vector3, ball: Vector3, stood: Vector3, delta: float) -> bool:
	var start: Vector3 = from - stood + warden.global_position
	# A ball that was put somewhere else has no way there.
	var most: float = (warden.target.body().linear_velocity.length() + STEP_SPEED) * delta * 2.0 + 1.0
	if not start.is_finite() or start.distance_to(ball) > most and not BallStep.by_blink(from, ball, most):
		start = ball
	var air := INF
	var steps := maxi(1, ceili(start.distance_to(ball) / WAY_STEP))
	for i in steps + 1:
		var at := start.lerp(ball, float(i) / steps)
		air = minf(air, warden.nearest_point(at).distance_to(at) - Tuning.RADIUS)
	var leaves := air > _nearest and _nearest <= BRUSH
	_nearest = minf(_nearest, air)
	return air <= TOUCH or leaves


# The tender steps into the descending arc. The ball is free to steer past it.
static func landing(origin: Vector3, at: Vector3, velocity: Vector3, bottom: bool, curve: float) -> Vector3:
	var here := at - origin
	var height := 3.0 if bottom else 13.0
	# A ball that left slowly comes down near the far wall: he steps that far out after it.
	var reach := 15.0 if bottom else 36.0
	# The bottom rises `curve` metres for every square metre of radial distance.
	# Find where the falling ball reaches the tender above that sloping floor.
	var lo := 0.0
	var hi := 4.0
	for i in 9:
		var t := (hi + lo) * 0.5
		var arc := here + velocity * t - Vector3.UP * 13.0 * t * t
		if arc.y > height + minf(reach * reach, arc.x * arc.x + arc.z * arc.z) * curve:
			lo = t
		else:
			hi = t
	var stride := (here + velocity * hi) * Vector3(1, 0, 1)
	stride = stride.limit_length(reach)
	return origin + stride + Vector3.UP * (height + stride.length_squared() * curve)


# Off to the pit side of a mouth, clear of the way in and of the mouth itself.
func _guard_post(terrain, i: int) -> Vector3:
	var lip := mouth(i)
	var side: Vector3 = ways[i].first.x
	if side.dot(centre - lip) < 0.0:
		side = -side
	var at := lip + side * (CLEAR_MOUTH + RACK_REACH + 2.0)
	return terrain.drop_point(at.x, at.z, 1.4)


# The floor of the lit mouth nearest `at` within `reach` of it, or Vector3.INF.
func _lit_mouth_near(at: Vector3, reach: float) -> Vector3:
	var found := Vector3.INF
	for i: int in [lit, alternate]:
		if i < 0:
			continue
		var lip := mouth(i)
		lip.y = ways[i].bed(lip)
		var flat := Vector2(at.x - lip.x, at.z - lip.z).length()
		if flat < reach and absf(at.y - lip.y) < CLEAR_RISE:
			reach = flat
			found = lip
	return found


# His body opens round a ball it hides, as the other big bodies do. It is painted after the fight
# opens and changes as he breaks, so the list is kept up.
func _list_body(warden, delta: float) -> void:
	_list_in -= delta
	if _list_in <= 0.0:
		_list_in = 0.5
		HordeCover.register_hull(warden)


# Whoever stands by a lit mouth walks off and nobody walks in. A rack is moved whole, and may not
# dive from there; a machine that cannot walk is taken away.
func _clear_mouths(delta: float) -> void:
	var moved := []
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if not foe is Enemy or not Enemy.is_ordinary_kind(foe.kind) or foe.is_dead():
			continue
		var at: Vector3 = foe.global_position
		var lip := _lit_mouth_near(at, CLEAR_MOUTH + 1.0) if clears_mouths else Vector3.INF
		foe.keep_off(lip, CLEAR_MOUTH)
		if not lip.is_finite():
			continue
		var rack = foe.get("swarm")
		if rack != null:
			if rack in moved:
				continue
			moved.append(rack)
			rack.end_dive()
			var away := ((at - lip) * Vector3(1, 0, 1)).normalized() * Enemy.WALK_OFF * delta
			rack.centre += away
			if rack.home is Vector3:
				rack.home += away
		elif foe.get("walk_speed") != null and foe.walk_speed <= 0.0:
			foe.withdraw()


# Keep the first two guards in scene order, excluding machines that
# can spawn reinforcements between this check and the next tick.
func _clear_bank() -> void:
	var guards := 0
	for foe in rig.get_tree().get_nodes_in_group("enemy"):
		if not foe is Enemy or not Enemy.is_ordinary_kind(foe.kind) or foe.is_dead():
			continue
		var offset: Vector3 = foe.global_position - centre
		var on_bank := Vector2(offset.x, offset.z).length() <= bowl.x + BANK_BEYOND
		# A fixed drill cannot plant its feet on a moving bank or inside
		# a twist. Leave the crews on the dry gallery in service.
		if foe.kind == "drill_crew" and (on_bank or ways.any(func(way): return way.contains(foe.global_position, 4.0))):
			foe.withdraw()
			continue
		if _left != 1 or not on_bank:
			continue
		if guards >= LAST_GUARDS or foe.kind in ["splitter", "dispatcher"]:
			foe.withdraw()
		else:
			guards += 1


func lose(left: int) -> void:
	_left = left
	pointed = -1
	_since_break = 0.0 if left < 4 else INF
	if is_instance_valid(cage):
		if left == 0:
			cage.fall_away()
		elif left >= 4:
			cage.stand()
		else:
			var rider: Object = _warden.target
			var ball: Node3D = rider.call("body")
			var going: Vector3 = ball.get("linear_velocity")
			cage.tear(4 - left, going, _warden.global_position - ball.global_position, _bars_lie)
	if left == 1:
		_clear_bank()
	# The guards he called are part of his fight: they and their marks go with him.
	if left == 0 and _brood != null:
		for drone in _brood.alive():
			drone.drop_out()
		_brood = null
	rig.drain(left)
	lit = -1
	alternate = -1
	riding = -1
	flying = -1
	_nearest = INF
	answering = -1
	way_out = false
	_age = 0.0
	_echo = -1.0
	_reply = RELAY if left in [2, 3] else -1.0
	_inside = left == 1 and _last.distance_to(centre) < KNOCK_REACH + 2.5
	_echo_below = Vector3.INF
	_next_mark = 6.0 if left == 4 else 0.48
	phrase.begin()
