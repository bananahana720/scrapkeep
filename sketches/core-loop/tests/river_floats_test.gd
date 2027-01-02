extends SceneTree
# smoke: solo fixed-fps=15 timeout=240s
# slow: 110 s beside other tests, most of them the start of the game and of park 2
# guards: src/world/river_floats.gd step _bring _strike next_float
# guards: src/world/park/dam_ride.gd grip current

const Game := preload("res://src/game.gd")
const Context := preload("res://src/core/context.gd")
const Intent := preload("res://src/movement/intent.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const RiverFloats := preload("res://src/world/river_floats.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Flow := preload("res://src/core/flow.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Events := preload("res://src/core/game_events.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

# The river over the dam of park 1 brings five floats. Whoever steers from one to the next rams all five and enters park 2
# much faster; whoever only holds on forward is not pushed about and still gets a good throw. A shot counts as a hit.

const WIDE_M := 84.0
# Slow, so that the good throw is the water's own and not the run-up's.
const ROLLS_MPS := 10.0
# To the side, for the ball that nobody steers: the water has to leave it just so.
const DRIFT_MPS := -4.0
# It is measured from this high over the foot, off the ground.
const OFF_GROUND_M := 15.0
# The air alone slows its drift by 0.004 m/s in a step at 60 Hz. More than this is a push.
const SAME_MPS := 0.02
const SLOWEST_MPS := 26.0
const FASTER_MPS := 20.0
# A hit may cost no speed up the dam. Of the whole speed the player's own steering takes up to GRIP_ACCEL meanwhile.
const HIT_LOSS := 0.01

var _t := T.new("river_floats_test")
var _source := Intent.Scripted.new()
var _game: Game
var _flow: Flow
var _player: PlayerBall
var _floats: RiverFloats
var _hits: Array[int] = []
var _into := 0.0


func _initialize() -> void:
	if _t.refused:
		return
	SimClock.ticks = true
	_go.call_deferred()


func _go() -> void:
	seed(5)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_flow = _game.flow
	_player = _game.player
	_player.source = _source
	_flow.press_start()
	_flow.choose_class(1)
	var events: Events = _game.events
	var _heard := events.launched.connect(func(v: Vector3) -> void: _into = v.length())
	await _shots()
	await _let_go()
	var _straight := await _ride("60 Hz, nobody steers", 60, 0.0, false)
	var drifts := await _ride("60 Hz, nobody steers, on a drift", 60, 0.0, false, DRIFT_MPS)
	for row: Array in [[60, -16.0], [90, 0.0], [120, 16.0]]:
		var hz: int = row[0]
		var x: float = row[1]
		var steers := await _ride("%d Hz from x %.0f, steering" % [hz, x], hz, x, true)
		var _faster := _t.check("%d Hz: five floats throw the ball into park 2 much faster than none" % hz,
			drifts > 0.0 and steers >= drifts + FASTER_MPS, "%.1f m/s against %.1f" % [steers, drifts])
	_game.free()
	quit(_t.verdict())


# Into park 1, its gates open, and rolling at the dam when the water comes. Ends with the floats there.
func _enter(label: String, hz: int, x: float, drift: float) -> bool:
	Engine.physics_ticks_per_second = hz
	_source.hold = {}
	_flow.enter_stage(1, Vector3.ZERO, false)
	for k in 2:
		await physics_frame
	_flow.unseal()
	var terrain: Terrain = _game.ctx.terrain
	var at := terrain.drop_point(x, 581.0, 1.1)
	for k in floori(DamRide.STILL * hz) - 2:
		_player.reset_to(at)
		await physics_frame
	_player.reset_to(at, Vector3(drift, 0.0, ROLLS_MPS))
	var camera: ChaseCamera = _game.camera
	camera.snap(Vector3.BACK, -0.1)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var gates: RewardGates = _game.build.gates
	gates.close()
	var events: Events = _game.events
	events.reward_chosen.emit("")
	_floats = _game.world.river_floats
	_hits.clear()
	_into = 0.0
	var _heard := _floats.struck.connect(func(i: int, _count: int) -> void: _hits.append(i))
	for k in 3 * hz:
		await physics_frame
		if not _floats.spots.is_empty():
			break
	var river: DamRide = _flow.river()
	var _five := _t.eq(label + ": the river brings five floats", _floats.spots.size(), 5)
	var _fresh := _t.eq(label + ": and none is taken yet", [_floats.hits, river.gain, _floats.next_float(river.foot)], [0, 0.0, _floats.spots[0]])
	var widest := 0.0
	for spot in _floats.spots:
		widest = maxf(widest, absf(spot.x - river.foot.x) + RiverFloats.FloatsView.WIDE)
	return _t.check(label + ": every float lies in the water", widest <= WIDE_M * 0.5, "%.1f m from the middle" % widest)


# A turret's bolt or an item's does nothing to a float, a player's takes it, once.
func _shots() -> void:
	var _in := await _enter("shots", 60, 0.0, 0.0)
	var river: DamRide = _flow.river()
	var bolts: Bolts = _game.combat.bolts
	var bodies := _floats.find_children("*", "StaticBody3D", false, false)
	for row: Array in [["persistent_actor", 3, 0], ["item_proc", 3, 0], ["weapon", 3, 1], ["weapon", 3, 1], ["weapon", 1, 2]]:
		var body: StaticBody3D = bodies[row[1]]
		bolts.on_world_hit.call({"source": row[0], "dir": Vector3.BACK}, body, body.global_position, Vector3.FORWARD)
		var want: int = row[2]
		var _same := _t.eq("a bolt of %s on float %d: floats taken, and what they add" % [row[0], row[1]],
			[_floats.hits, river.gain], [want, want * RiverFloats.GAIN_MPS])


# A blow by hand that reaches a float takes it, an item's own blast does not.
func _blasts() -> void:
	var ctx: Context = _game.ctx
	for by_hand: bool in [false, true]:
		ctx.break_props(_floats.spots[2], 2.0, "sticky", by_hand)
		var _same := _t.eq("a blast, by hand %s: floats taken" % by_hand, _floats.hits, 3 if by_hand else 2)


# A ball that gets out of the water finds the same floats there when it comes back, in sight, and none is solid meanwhile.
func _let_go() -> void:
	_blasts()
	var terrain: Terrain = _game.ctx.terrain
	var bodies := _floats.find_children("*", "StaticBody3D", false, false)
	for k in 5:
		_player.reset_to(terrain.drop_point(0.0, 500.0, 1.1))
		await physics_frame
	var _out := _t.check("the water has let go of the ball", not _flow.ride_carrying())
	var solid := bodies.filter(func(body: StaticBody3D) -> bool: return body.collision_layer != 0)
	var _soft := _t.eq("no float is solid then", solid.size(), 0)
	_player.reset_to(terrain.drop_point(0.0, 583.0, 1.1), Vector3.BACK * ROLLS_MPS)
	for k in 10:
		await physics_frame
	# Minutes may pass on the yard.
	_floats.view.step(60.0)
	var drums := _floats.view.find_children("*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return part.is_visible_in_tree())
	var _seen := _t.check("and they are still in sight", not drums.is_empty())
	var _again := _t.eq("back in the water the same floats are left", [_flow.ride_carrying(), _floats.hits], [true, 3])


# Over the dam with a real ball. Gives the speed it enters park 2 with.
func _ride(label: String, hz: int, x: float, steers: bool, drift := 0.0) -> float:
	var _in := await _enter(label, hz, x, drift)
	var pushed := 0.0
	var worst_up := INF
	var worst := INF
	var side := INF
	var river: DamRide = _flow.river()
	var ticks := 0
	while _into == 0.0 and ticks < 14 * hz:
		if steers:
			var at := _player.shown_position()
			var to := _floats.next_float(at)
			var aside := clampf(((to.x - at.x) * 4.0 - _player.state.velocity.x) / 8.0, -1.0, 1.0) if to.is_finite() else 0.0
			_source.hold = {"move": Vector2(-aside, 1.0)}
		var was := _player.state.velocity
		var had := _hits.size()
		await physics_frame
		ticks += 1
		if _into > 0.0:
			break
		if _hits.size() > had:
			worst_up = minf(worst_up, _player.state.velocity.y - was.y)
			worst = minf(worst, _player.state.velocity.length() - was.length())
		if _player.shown_position().y > river.foot.y + OFF_GROUND_M:
			pushed = maxf(pushed, absf(_player.state.velocity.x - was.x))
			side = _player.state.velocity.x
	print("RIDE %s: %.1f s, hits %s, %.1f m/s into park 2" % [label, float(ticks) / hz, _hits, _into])
	if steers:
		var _all := _t.eq(label + ": rams all five", _hits, [0, 1, 2, 3, 4] as Array[int])
		var _kept := _t.check(label + ": no hit slows the ball", worst_up >= -HIT_LOSS and worst >= -DamRide.GRIP_ACCEL / hz,
			"worst step %.3f m/s up the dam, %.3f in all" % [worst_up, worst])
	else:
		var _few := _t.check(label + ": rams none", _hits.is_empty(), str(_hits))
		var _free := _t.check(label + ": the water does not push it to the side", side != INF and absf(side) >= absf(drift) * 0.5 and pushed <= SAME_MPS,
			"still drifts at %.2f m/s, at most %.4f in one step" % [side, pushed])
		var _good := _t.check(label + ": and still gets a good throw", _into - _hits.size() * RiverFloats.GAIN_MPS >= SLOWEST_MPS, "%.1f m/s" % _into)
	return _into
