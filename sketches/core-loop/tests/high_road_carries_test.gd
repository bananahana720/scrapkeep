# smoke: solo timeout=300s (rides the Dam's high road at three clocks, four speeds and three places across)
extends SceneTree

const Drive := preload("res://tools/support/powerhouse_drive.gd")
const Sweep := preload("res://src/world/park/pipe_sweep.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# The bend of the Dam's high road (park_dam.json high_road) turns the ball by 85 degrees and takes nothing for it.
# Ridden with the water still, which would push a lost speed back up. The other tests of this road read the speed a
# driver has behind it, with the water on.

const CLOCKS := [60, 90, 120]
const SPEEDS := [25.0, 40.0, 55.0, 70.0]
## Below this the ball's own drive gains on the climb, and what the bend takes no longer shows in the speed behind it.
const READS_FROM := 40.0
const ACROSS := [-3.0, 0.0, 3.0]
## Speed lost beyond what the climb, the rolling and the air take, as a share of what a ball would have left.
const MAY_LOSE := 0.05
## At 60 Hz the ball flies half as far again between two looks at the wall as at the game's own 90 Hz, and one ride takes 5.2 %.
const MAY_LOSE_AT_60 := 0.06
## The hardest single step of the clock, in m/s. A straight road takes 0.0, a blow is felt from about 5.
const BLOW_MPS := 3.0
## A ball that brakes on the road for a second must have lost at least this share of its speed.
const BRAKES := 0.2
const BRAKE_FROM := 30.0
const PLANT_CLOCK := 90
const PLANT_SPEED := 55.0
## The same road as it was: hardly any foot under its walls, so the outer one stands up like a corner.
const CORNERED := [[24, 0, 8, 6, 1.5, 0], [29.0, -42, 6, 6, 2, 32], [29.0, -43, 4, 6, 2, 30], [6, 0, 2, 6, 1.5, 16.0]]
const GRIP := 0.9

var _t := T.new("high_road_carries_test")
var _game: Node
var _row: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1)
	_game = await Drive.boot(self)
	var rows: Array = _game.ctx.terrain.map().park["pipe_rows"]
	_row = rows.filter(func(row: Dictionary) -> bool: return row["id"] == "high_road")[0]
	for clock: int in CLOCKS:
		var kept := await _brake(clock)
		_t.check("%d Hz: the brake holds although nothing grips" % clock, kept <= 1.0 - BRAKES, "%.0f %% left" % (kept * 100.0))
	# A trace of grip holds no ball, but it is enough for the water to push on.
	_row["grip"] = 0.01
	await _lay()
	var pushed := await _brake(PLANT_CLOCK)
	_row["grip"] = 0
	_t.check("planted: water that goes on pushing beats the brake", pushed > 1.0 - BRAKES, "%.0f %% left" % (pushed * 100.0))
	_row.merge({"flow_mps": 0, "push": 0, "carry": 0}, true)
	await _lay()
	for clock: int in CLOCKS:
		for speed: float in SPEEDS:
			for across: float in ACROSS:
				var ride := await _ride(clock, speed, across)
				var named := "%d Hz, %.0f m/s, %+.0f m across" % [clock, speed, across]
				_t.check("%s: the ball gets to the road's end" % named, ride.through)
				_t.check("%s: no blow" % named, ride.blow <= BLOW_MPS, "%.1f m/s in one step" % ride.blow)
				if speed >= READS_FROM:
					_t.check("%s: the bend takes nothing" % named, ride.lost <= (MAY_LOSE_AT_60 if clock == 60 else MAY_LOSE), "%.1f %%" % (ride.lost * 100.0))
	var laid := _row.duplicate(true)
	_row["grip"] = GRIP
	await _lay()
	var gripped := await _ride(PLANT_CLOCK, PLANT_SPEED, 0.0)
	_t.check("planted: a road that grips grinds the speed away", gripped.lost > MAY_LOSE, "%.0f %%" % (gripped.lost * 100.0))
	_row.merge(laid, true)
	_row["legs"] = CORNERED
	await _lay()
	var hardest := 0.0
	for across: float in ACROSS:
		hardest = maxf(hardest, (await _ride(PLANT_CLOCK, PLANT_SPEED, across)).blow)
	_t.check("planted: a wall that stands up like a corner hits the ball", hardest > BLOW_MPS, "%.1f m/s in one step" % hardest)
	quit(_t.verdict())


func _lay() -> void:
	_game.world.rebuild_pipe_works()
	for i in 4:
		await physics_frame


## What share of its speed a ball has left after braking for a second.
func _brake(clock: int) -> float:
	Engine.physics_ticks_per_second = clock
	var player = _game.player
	var start: Sweep.Frame = Sweep.frames(_row)[3]
	player.source.hold = {}
	player.reset_to(start.at + start.up * (Tuning.RADIUS + 0.03), start.forward * BRAKE_FROM)
	_game.camera.snap(start.forward)
	for tick in clock:
		player.source.hold = {"move": Vector2(0, -1), "brake_held": true}
		await physics_frame
	return player.state.velocity.length() / BRAKE_FROM


## A ball set on the road's start and driven with forward held and the view on its travel.
func _ride(clock: int, speed: float, across: float) -> Dictionary:
	Engine.physics_ticks_per_second = clock
	var player = _game.player
	var tuning = _game.ctx.tuning
	var fast: float = tuning.f("cruise") * SpeedTier.MULTIPLES[SpeedTier.FAST]
	var path := Sweep.frames(_row)
	var start: Sweep.Frame = path[3]
	player.source.hold = {}
	player.reset_to(start.at + start.right * across + start.up * (Tuning.RADIUS + 0.03 + Sweep.rise(start, across)),
		start.forward * speed)
	_game.camera.snap(start.forward)
	var ride := {"through": false, "blow": 0.0, "lost": 1.0}
	var first := -1.0
	var before := -1.0
	var usual := 0.0
	var next := 0
	for tick in int(160.0 / speed * clock):
		var travel: Vector3 = player.state.velocity
		_game.camera.yaw = atan2(-travel.x, -travel.z)
		player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		var velocity: Vector3 = player.state.velocity
		var at: Vector3 = player.ball_position()
		while next < path.size() - 1 and (at - path[next + 1].at).dot(path[next + 1].forward) > 0.0:
			next += 1
		# Twice the energy of a kilogram: what a ball that lost nothing would still have at any height.
		var height: float = 2.0 * tuning.f("gravity") * at.y
		var energy: float = velocity.length_squared() + height
		if before < 0.0:
			first = energy
		else:
			ride.blow = maxf(ride.blow, sqrt(maxf(0.0, before - height)) - velocity.length())
		before = energy
		var drag: float = tuning.f("rolling_resistance") if player.state.grounded else Rules.air_drag(velocity.length(), fast)
		usual += 2.0 * drag * velocity.length() / clock
		if next >= path.size() - 2:
			ride.through = true
			ride.lost = 1.0 - velocity.length() / sqrt(maxf(1.0, first - usual - height))
			break
	return ride
