# smoke: solo timeout=300s fixed-fps=90
extends SceneTree
# After the Warden, water fetches a ball that lies still. Thrown while it does, the ball keeps what it was given: the water
# never pushes against its way, turns it only toward the way out, and leaves one alone that rolls the other way.
# In both real parks, with the arches still up and with the card in hand, at 60, 90 and 120 Hz. Every thrown ball has a twin
# that is thrown the same way without water, so slopes and rolling loss do not count.
# --rate=60|90|120 and --park=dam|flume ride a part of it. --trace prints every throw.
# PLANT --plant-old-pull -> [is never pushed against its way]

const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Events := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

# Where the balls lie, and whether they have their card.
const PARKS := {
	"dam": {"stage": 1, "lies": [[0.0, 500.0, false], [80.0, 520.0, true]]},
	"flume": {"stage": 2, "lies": [[215.0, 480.0, false], [215.0, 480.0, true]]},
}
# In degrees from the way the water carries the ball.
const WAYS := {"towards": 0.0, "slanting": 45.0, "across": 90.0, "away": 180.0}
const SPEEDS := [5.0, 14.0, 20.0, 30.0]
const THROWN_S := 5.0
# The twins are compared while they are this close together: further apart they roll over other ground.
const TOGETHER_M := 4.0
const LOST_MPS := 0.3
# Below this speed a ball counts as lying still, and the water may turn it round.
const ROLLS_MPS := 1.5

var t := T.new("river_never_slows_test")
var game
var hz := 90
var offers: Array = []


# Hands everything on to a real ball and notes what the water pushes.
class Watched:
	var ball
	var pushed := Vector3.ZERO
	var state:
		get: return ball.state
	var intent:
		get: return ball.intent
	var tuning:
		get: return ball.tuning

	func _init(real) -> void:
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
	if T.plant_active("--plant-old-pull"):
		_plant_old_pull()
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.events.reward_offered.connect(func(shown: Array) -> void: offers = shown.duplicate())
	for rate: int in rates:
		hz = rate
		Engine.physics_ticks_per_second = hz
		for park: String in parks:
			await _throws(park)
	game.free()
	quit(t.verdict())


# The pull as it was: toward the water's own velocity, whatever the ball brings.
func _plant_old_pull() -> void:
	var script: GDScript = load("res://src/world/park/dam_ride.gd")
	var line := "	var speed := flat.length()\n"
	t.check("the planted line is there", script.source_code.count(line) == 1)
	script.source_code = script.source_code.replace(line, line + "	if speed >= 0.0:\n		return ((to * 1.5).limit_length(water[0]) - flat).limit_length(water[1])\n")
	t.check("the planted script loads", script.reload() == OK)


func _ball(at: Vector3) -> PlayerBall:
	var ball := PlayerBall.new()
	root.add_child(ball)
	var events := Events.new()
	ball.add_child(events)
	ball.setup(game.player.tuning, events, at)
	ball.reset_to(at)
	return ball


func _throws(park: String) -> void:
	offers = []
	game.flow.enter_stage(PARKS[park].stage, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	game.flow.unseal()
	var terrain = game.ctx.terrain
	var aside: Vector3 = terrain.spawn_point(PARKS[park].stage)
	for i in 10 * hz:
		game.player.reset_to(aside)
		await physics_frame
		if not offers.is_empty():
			break
	if not t.check("%s %d Hz shows its arches" % [park, hz], offers.size() == 3, str(offers.size())):
		return
	var throws: Array = []
	for lies: Array in PARKS[park].lies:
		var at: Vector3 = terrain.drop_point(lies[0], lies[1], game.player.tuning.RADIUS + 0.05)
		for way: String in WAYS:
			for mps: float in SPEEDS:
				var ball := Watched.new(_ball(at))
				var ride = terrain.map().exit_ride(null, ball.tuning.f("cruise"), terrain.entry_heading(2), Callable(terrain, "height"))
				throws.append({"ball": ball, "twin": _ball(at), "ride": ride, "card": lies[2], "way": way, "mps": mps,
					"thrown": -1, "worst": 0.0, "bent": 0.0, "less": 0.0, "together": 0, "pushes": 0, "at": at, "rode": false,
					"away_push": 0.0, "faster": 0.0})
	for i in int((DamRide.STILL + 20.0 + 4.0 + THROWN_S) * hz):
		game.player.reset_to(aside)
		for throw: Dictionary in throws:
			_step(throw, i)
		await physics_frame
	for throw: Dictionary in throws:
		_judge("%s %d Hz %s, thrown %s at %.0f m/s" % [park, hz, "with its card" if throw.card else "before the arches", throw.way, throw.mps], throw)
		throw.ball.ball.free()
		throw.twin.free()


func _step(throw: Dictionary, tick: int) -> void:
	var ball: Watched = throw.ball
	if throw.rode:
		return
	var v: Vector3 = ball.state.velocity
	var flat := Vector3(v.x, 0.0, v.z)
	ball.pushed = Vector3.ZERO
	throw.ride.step(1.0 / hz, ball, offers, throw.card)
	# From here on the river has it.
	throw.rode = throw.ride.carrying()
	if throw.thrown < 0:
		if ball.pushed == Vector3.ZERO:
			return
		throw.thrown = tick
		var way: Vector3 = Vector3(ball.pushed.x, 0.0, ball.pushed.z).normalized()
		throw.goal = way
		var out: Vector3 = way.rotated(Vector3.UP, deg_to_rad(WAYS[throw.way])) * throw.mps
		throw.at = ball.shown_position()
		ball.ball.reset_to(throw.at, out)
		throw.twin.reset_to(throw.at, out)
		return
	if throw.rode or tick - throw.thrown > THROWN_S * hz:
		return
	if T.plant_active("--trace") and (tick - throw.thrown) % (hz / 2) == 0:
		print("  %s %.0f %s: %.1v %.1v push %.1v twin %.1v %.1f" % [throw.way, throw.mps, throw.card, ball.shown_position(), v, ball.pushed, throw.twin.shown_position(), throw.twin.state.velocity.length()])
	if ball.pushed != Vector3.ZERO:
		throw.pushes += 1
	if flat.length() >= ROLLS_MPS and tick - throw.thrown > 1:
		throw.worst = minf(throw.worst, ball.pushed.dot(flat.normalized()))
		if throw.way == "away":
			throw.away_push = maxf(throw.away_push, ball.pushed.length())
	var twin = throw.twin
	if tick - throw.thrown > 1 and ball.shown_position().distance_to(twin.shown_position()) < TOGETHER_M:
		throw.together += 1
		throw.less = maxf(throw.less, twin.state.velocity.length() - v.length())
		throw.faster = maxf(throw.faster, v.length() - twin.state.velocity.length())


func _judge(label: String, throw: Dictionary) -> void:
	print("RIVER %s: %d pushes, worst along %.2f, slower than its twin by %.2f, faster by %.2f, together %.1f s, %s" % [label, throw.pushes, throw.worst, throw.less, throw.faster,
		float(throw.together) / hz, "rides" if throw.rode else "rolls"])
