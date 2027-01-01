# smoke: solo timeout=480s fixed-fps=90
# slow: every throw rolls for 5 s beside a twin, in two real parks, at 60, 90 and 120 Hz
extends SceneTree
# After the Warden, water fetches a ball that lies still. Thrown while it does, the ball keeps what it was given: the water
# never pushes against its way, turns it only toward the way out, and leaves one alone that rolls the other way.
# In both real parks, with the arches still up and with the card in hand, at 60, 90 and 120 Hz. Every thrown ball has a twin
# that is thrown the same way without water, so slopes and rolling loss do not count.
# --rate=60|90|120 and --park=dam|flume ride a part of it. --trace prints every throw. The game's own ball waits as long as
# a player's: at 90 Hz, or at the one rate asked for.
# PLANT --rate=90 --park=dam --plant-old-pull -> [dam 90 Hz before the arches, thrown away on its way at 14 m/s is never pushed against its way]
# PLANT --rate=90 --park=dam --plant-no-throw -> [dam 90 Hz with its card, thrown away on its way at 14 m/s is left alone while it rolls away]
# PLANT --rate=90 --park=dam --plant-hard-turn -> [dam 90 Hz before the arches, thrown slanting at 30 m/s is turned no harder than the water may]

const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Events := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Flow := preload("res://src/core/flow.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

# Where the balls lie, and whether they have their card.
const PARKS := {
	"dam": {"stage": 1, "lies": [[-80.0, 500.0, false], [60.0, 565.0, true]]},
	"flume": {"stage": 2, "lies": [[215.0, 480.0, false], [215.0, 480.0, true]]},
}
# Balls that nobody throws, as [x, z, with its card, the seconds they took from the water's first push to the arches or into
# the river when it still braked every ball].
const RESTS := {
	"dam": [[-80.0, 515.0, false, 16.9], [-20.0, 500.0, false, 7.9], [60.0, 605.0, false, 8.8], [60.0, 440.0, true, 12.2], [100.0, 560.0, true, 9.4]],
	"flume": [[270.0, 528.0, false, 6.5], [315.0, 512.0, false, 8.1], [180.0, 464.0, true, 10.1], [225.0, 480.0, true, 6.4], [210.0, 528.0, true, 16.4]],
}
# In degrees from the way the water carries the ball.
const WAYS := {"towards": 0.0, "slanting": 45.0, "across": 90.0, "away": 180.0}
const SPEEDS := [5.0, 14.0, 20.0, 30.0]
# A ball the water has carried for a while already, and how it is thrown then.
const CARRIED_S := 1.5
const CARRIED := [["away", 5.0], ["away", 14.0], ["across", 14.0], ["towards", 20.0]]
# A ball that its player sped up with the keys, bit by bit, and that still rolls the other way when the water takes hold.
const DRIVEN := [["off", 8.0], ["off", 12.0]]
const DRIVEN_S := 0.4
const THROWN_S := 5.0
# The game waits 20 s before the water takes a ball. The game's own ball lies that long, the others only this long.
const LIES_S := 1.0
# The twins are compared while they are this close together and neither has hit what the other has not.
const TOGETHER_M := 4.0
const HIT_MPS := 1.0
# Half the row of arches, and a ball beside it.
const ROW_M := 20.0
const LOST_MPS := 0.3
# How far the way of a fast slanting ball bends towards the water's own, against its twin.
const BENDS_DEG := 2.0
# The most the water may turn a thrown ball: a push of this many m/s2 on a slow one, and ever less on one that is faster than
# this many m/s. No pull that hard toward a stream that fast can turn it more, wherever its goal lies.
const TURNS_ACCEL := 9.0
const TURNS_MPS := 10.0
# Below this speed a ball counts as lying still, and the water may turn it round.
const ROLLS_MPS := 1.5

var t := T.new("river_never_slows_test")
var game: Game
var hz := 90
var offers: Array = []


# Hands everything on to a real ball and notes what the water pushes.
class Watched:
	var ball: PlayerBall
	var pushed := Vector3.ZERO
	var state: BallState:
		get: return ball.state
	var intent: Intent:
		get: return ball.intent
	var tuning: Tuning:
		get: return ball.tuning

	func _init(real: PlayerBall) -> void:
		ball = real

	func shown_position() -> Vector3:
		return ball.shown_position()

	func held_heading() -> Vector3:
		return ball.held_heading()

	func view_basis() -> Basis:
		return ball.view_basis()

	func add_external_accel(accel: Vector3) -> void:
		pushed += accel
		ball.add_external_accel(accel)


# A ball that is thrown and its twin without water. No ride: the game's own ball.
class Throw:
	var ball: Watched
	var twin: PlayerBall
	var ride: DamRide
	var card: bool
	var way: String
	var mps: float
	var carried: float
	var done := false
	var since := -1
	var taken := -1
	var goal := Vector3.ZERO
	var was := Vector3.ZERO
	var twin_was := Vector3.ZERO
	var level := true
	var against := 0.0
	var nudged := 0.0
	var away_s := 0.0
	var slower := 0.0
	var hurried := 0.0
	# The hardest push to the side, as a share of what the water may.
	var turned := 0.0
	var bends := 0.0
	var together_s := 0.0

	func _init(real: PlayerBall, beside: PlayerBall, water: DamRide, with_card: bool, kind: Array) -> void:
		ball = Watched.new(real)
		twin = beside
		ride = water
		card = with_card
		way = kind[0]
		mps = kind[1]
		carried = kind[2]


# A ball that nobody throws.
class Rest:
	var ball: Watched
	var ride: DamRide
	var spot: Array
	var taken := -1
	var came := -1
	var past := INF

	func _init(real: PlayerBall, water: DamRide, row: Array) -> void:
		ball = Watched.new(real)
		ride = water
		spot = row


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	var rates := [60, 90, 120]
	var parks: Array = PARKS.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			rates = [int(arg.trim_prefix("--rate="))]
		elif arg.begins_with("--park="):
			parks = [arg.trim_prefix("--park=")]
	# The pull as it was: toward the water's own velocity, whatever the ball brings.
	if T.plant_active("--plant-old-pull"):
		_plant("	var speed := flat.length()\n", "	var speed := flat.length()\n	if speed >= 0.0:\n		return ((to * 1.5).limit_length(FETCH_MPS) - flat).limit_length(FETCH_ACCEL)\n")
	if T.plant_active("--plant-no-throw"):
		_plant("jolt.length() > JOLT_MPS", "jolt.length() > 1.0e9")
	if T.plant_active("--plant-hard-turn"):
		_plant("	if thrown:\n		turn =", "	if false:\n		turn =")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	var flow: Flow = game.flow
	flow.press_start()
	flow.choose_class(1)
	var events: Events = game.events
	@warning_ignore("return_value_discarded")
	events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	for rate: int in rates:
		hz = rate
		Engine.physics_ticks_per_second = hz
		for park: String in parks:
			await _throws(park, hz == 90 or rates.size() == 1)
	game.free()
	quit(t.verdict())


func _plant(line: String, instead: String) -> void:
	var script: GDScript = load("res://src/world/park/dam_ride.gd")
	@warning_ignore("return_value_discarded")
	t.check("the planted line is there", script.source_code.count(line) == 1, line)
	script.source_code = script.source_code.replace(line, instead)
	@warning_ignore("return_value_discarded")
	t.check("the planted script loads", script.reload() == OK)


func _ball(at: Vector3) -> PlayerBall:
	var ball := PlayerBall.new()
	root.add_child(ball)
	var events := Events.new()
	ball.add_child(events)
	ball.setup(game.player.tuning, events, at)
	ball.reset_to(at)
	return ball


func _throws(park: String, with_own: bool) -> void:
	offers = []
	var flow: Flow = game.flow
	var own: PlayerBall = game.player
	flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	flow.unseal()
	var terrain: Terrain = game.ctx.terrain
	var lies: Array = PARKS[park].lies
	var bed: Vector3 = terrain.drop_point(lies[0][0], lies[0][1], game.player.tuning.RADIUS + 0.05)
	own.reset_to(bed)
	for i in 10 * hz:
		await physics_frame
		if not offers.is_empty():
			break
	if not t.check("%s %d Hz shows its arches" % [park, hz], offers.size() == 3, str(offers.size())):
		return
	var throws: Array[Throw] = []
	for spot: Array in lies:
		var at: Vector3 = terrain.drop_point(spot[0], spot[1], game.player.tuning.RADIUS + 0.05)
		var kinds: Array = CARRIED.map(func(kind: Array) -> Array: return kind + [CARRIED_S])
		kinds.append_array(DRIVEN.map(func(kind: Array) -> Array: return kind + [-DRIVEN_S]))
		for way: String in WAYS:
			for mps: float in SPEEDS:
				kinds.append([way, mps, 0.0])
		for kind: Array in kinds:
			throws.append(Throw.new(_ball(at), _ball(at), _water(), spot[2], kind))
	# The game's own ball, with the ride that the game itself runs.
	if with_own:
		throws.append(Throw.new(own, _ball(bed), null, false, ["slanting", 20.0, 0.0]))
	var rests: Array[Rest] = []
	for spot: Array in RESTS[park]:
		var lies_at: Vector3 = terrain.drop_point(spot[0], spot[1], game.player.tuning.RADIUS + 0.05)
		rests.append(Rest.new(_ball(lies_at), _water(), spot))
	for i in int((DamRide.STILL + 20.0 + THROWN_S + 1.0) * hz):
		if not with_own or i < (DamRide.STILL + 20.0) * hz:
			own.reset_to(bed)
		for throw: Throw in throws:
			if not throw.done:
				_step(throw, i)
		for rest: Rest in rests:
			if rest.came < 0:
				_rest(rest, i)
		await physics_frame
		if throws.all(func(throw: Throw) -> bool: return throw.done) and rests.all(func(rest: Rest) -> bool: return rest.came >= 0):
			break
	# Off the way out again, or the game goes on into the next park.
	own.reset_to(bed)
	for throw: Throw in throws:
		_judge("%s %d Hz %s%s, %s %s at %.0f m/s" % [park, hz, "the game's own ball " if throw.ride == null else "", "with its card" if throw.card else "before the arches",
			"driven" if throw.carried < 0.0 else "thrown", throw.way + (" on its way" if throw.carried > 0.0 else ""), throw.mps], throw)
		if throw.ride != null:
			throw.ball.ball.free()
		throw.twin.free()
	for rest: Rest in rests:
		var took: float = float(rest.came - rest.taken) / hz
		@warning_ignore("return_value_discarded")
		t.check("%s %d Hz a ball at rest at %s %s arrives as soon as before" % [park, hz, rest.spot.slice(0, 2), "with its card" if rest.spot[2] else "before the arches"],
			rest.taken >= 0 and rest.came >= 0 and took <= rest.spot[3], "%.1f s of %.1f, at %.0v" % [took, rest.spot[3], rest.ball.shown_position()])
		rest.ball.ball.free()


func _water() -> DamRide:
	var terrain: Terrain = game.ctx.terrain
	var map: ParkMap = terrain.map()
	var tuning: Tuning = game.player.tuning
	var ride := map.exit_ride(null, tuning.f("cruise"), terrain.entry_heading(2), Callable(terrain, "height"))
	ride.pickup = LIES_S
	return ride


# One tick of a ball that nobody throws.
func _rest(rest: Rest, tick: int) -> void:
	rest.ball.pushed = Vector3.ZERO
	@warning_ignore("return_value_discarded")
	rest.ride.step(1.0 / hz, rest.ball, offers, rest.spot[2])
	if rest.taken < 0 and rest.ball.pushed != Vector3.ZERO:
		rest.taken = tick
	var from: Vector3 = rest.ball.shown_position() - offers[1].at
	var was: float = rest.past
	var facing: Vector3 = offers[1].facing
	rest.past = from.dot(facing)
	if rest.ride.carrying() if rest.spot[2] else was < 0.0 and rest.past >= 0.0 and absf(from.dot(facing.cross(Vector3.UP))) < ROW_M:
		rest.came = tick
		rest.ball.ball.set_frozen(true)


# Whether the river itself has the ball: on its way out, or in the shallow water before the Dam. Its current is another
# force than the one that fetches a ball.
func _in_river(ride: DamRide, at: Vector3) -> bool:
	var from: Vector3 = at - ride.foot
	return ride.carrying() or ride.profile != "channel" and from.z >= DamRide.APRON and absf(from.x) <= ride.half_width_at(from.z) + game.player.tuning.RADIUS


# One tick of one ball: it lies until the water takes it, is thrown, and rolls until the river has it or it lies again.
func _step(throw: Throw, tick: int) -> void:
	var ball: Watched = throw.ball
	var v: Vector3 = ball.state.velocity
	var flat := Vector3(v.x, 0.0, v.z)
	ball.pushed = Vector3.ZERO
	if throw.ride != null:
		@warning_ignore("return_value_discarded")
		throw.ride.step(1.0 / hz, ball, offers, throw.card)
	if throw.since < 0 and throw.carried < 0.0:
		_speed_up(throw, tick)
		return
	if throw.since < 0:
		var push := ball.pushed if throw.ride != null else (flat if flat.length() > 0.5 else Vector3.ZERO)
		if push != Vector3.ZERO and throw.taken < 0:
			throw.taken = tick
		if throw.taken < 0 or tick - throw.taken < throw.carried * hz:
			return
		throw.since = tick
		throw.goal = Vector3(push.x, 0.0, push.z).normalized() if throw.carried == 0.0 else flat.normalized()
		var out: Vector3 = throw.goal.rotated(Vector3.UP, deg_to_rad(WAYS[throw.way])) * throw.mps
		var at: Vector3 = ball.shown_position()
		ball.ball.reset_to(at, out)
		throw.twin.reset_to(at, out)
		throw.was = out
		throw.twin_was = out
		return
	if throw.carried < 0.0 and throw.taken < 0:
		# Until the water takes hold both balls roll alone.
		throw.since = tick
		throw.was = v
		throw.twin_was = throw.twin.state.velocity
		if tick >= (LIES_S + (0.0 if throw.ride.profile == "channel" else DamRide.STILL)) * hz:
			throw.taken = tick
		return
	var rolls: int = tick - throw.since
	if rolls < 2:
		return
	if flat.length() < ROLLS_MPS or rolls > THROWN_S * hz or throw.ride != null and _in_river(throw.ride, ball.shown_position()):
		throw.done = true
		if throw.ride != null:
			ball.ball.set_frozen(true)
		throw.twin.set_frozen(true)
		return
	throw.against = minf(throw.against, ball.pushed.dot(flat.normalized()))
	var may: float = TURNS_ACCEL * minf(1.0, TURNS_MPS / flat.length())
	throw.turned = maxf(throw.turned, Vector3(ball.pushed.x, 0.0, ball.pushed.z).slide(flat.normalized()).length() / may)
	if flat.length() >= DamRide.FETCH_MPS:
		throw.hurried = maxf(throw.hurried, ball.pushed.dot(flat.normalized()))
	if flat.normalized().dot(throw.goal) < -0.7:
		throw.away_s += 1.0 / hz
		throw.nudged = maxf(throw.nudged, ball.pushed.length())
	var twin_v: Vector3 = throw.twin.state.velocity
	throw.level = throw.level and (v - throw.was).distance_to(twin_v - throw.twin_was) < HIT_MPS \
		and ball.shown_position().distance_to(throw.twin.shown_position()) < TOGETHER_M
	throw.was = v
	throw.twin_was = twin_v
	if throw.level:
		throw.together_s += 1.0 / hz
		# Also slower at one height: the twin may be over a crest a moment sooner.
		var higher: float = throw.twin.shown_position().y - ball.shown_position().y
		var there: float = sqrt(maxf(0.0, twin_v.length_squared() + 2.0 * ball.tuning.f("gravity") * higher))
		throw.slower = maxf(throw.slower, minf(twin_v.length(), there) - v.length())
		throw.bends = rad_to_deg(Vector3(twin_v.x, 0.0, twin_v.z).angle_to(throw.goal) - flat.angle_to(throw.goal))
	if T.plant_active("--trace") and rolls % roundi(hz * 0.5) == 0:
		print("  %s %.0f: %.1v %.1v pushed %.1v, twin %.1v %.1v" % [throw.way, throw.mps, ball.shown_position(), v, ball.pushed, throw.twin.shown_position(), twin_v])


# Drives a ball and its twin up to speed away from the arches in many small steps, as held keys do.
func _speed_up(throw: Throw, tick: int) -> void:
	var to: Vector3 = offers[1].at - throw.ball.shown_position()
	throw.goal = Vector3(to.x, 0.0, to.z).normalized() if throw.goal == Vector3.ZERO else throw.goal
	if tick < int(DRIVEN_S * hz):
		for ball: PlayerBall in [throw.ball.ball, throw.twin]:
			ball.add_external_accel(-throw.goal * throw.mps / DRIVEN_S)
		return
	throw.since = tick


func _judge(label: String, throw: Throw) -> void:
	if not t.check(label + " is taken from rest and rolls beside its twin", throw.since >= 0 and throw.together_s >= 0.4, "%.1f s" % throw.together_s):
		return
	if throw.ride != null:
		@warning_ignore("return_value_discarded")
		t.check(label + " is never pushed against its way", throw.against >= -0.01, "%.2f m/s2" % throw.against)
		@warning_ignore("return_value_discarded")
		t.check(label + " is turned no harder than the water may", throw.turned <= 1.01, "%.2f of it" % throw.turned)
	@warning_ignore("return_value_discarded")
	t.check(label + " is never slower than without water", throw.slower <= LOST_MPS, "%.2f m/s" % throw.slower)
	if throw.way == "away":
		@warning_ignore("return_value_discarded")
		t.check(label + " is left alone while it rolls away", throw.away_s > 0.4 and throw.nudged == 0.0, "%.2f m/s2 at most in %.1f s" % [throw.nudged, throw.away_s])
	if throw.way == "slanting" and throw.mps >= 20.0:
		@warning_ignore("return_value_discarded")
		t.check(label + " is turned to the way out and not hurried", throw.bends >= BENDS_DEG and throw.hurried <= 0.01, "%.1f degrees, %.2f m/s2" % [throw.bends, throw.hurried])
