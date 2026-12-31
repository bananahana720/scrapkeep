# smoke: solo timeout=600s fixed-fps=90 args=--table=park (rolls the ball into every red mark and every flood of the pump)
extends SceneTree

# Every blow of the Flume's Warden can be avoided by a player who reacts half a second late. A ball steered aside is out
# of the red ring before the water bursts, at every speed, and one that turns to the bank is dry before the flood burns,
# wherever it was and whichever way it rolled, light or heavy.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Combat := preload("res://src/combat/combat.gd")
const Warden := preload("res://src/combat/warden.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Activities := preload("res://src/world/activities.gd")
const World := preload("res://src/world/world.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")
const REACTS := 0.5
const LATE := 0.8
const SPEEDS := [10.0, 15.0, 20.0, 25.0]
# How far from the pump, along the bank (0) or toward the pump (1), and how fast.
const STARTS := [[8.0, 0, 0.0], [14.0, 0, 0.0], [8.0, 0, 10.0], [20.0, 1, 10.0], [20.0, 1, 20.0], [24.0, 1, 20.0], [26.0, 1, 20.0], [26.0, 1, 28.0]]
# Which way from the pump, as a yaw: the bank, the outlet with its leaves, and beside it.
const SIDES := [-PI / 2.0, 0.0, 0.39, -0.39, PI]
const HEAVY_SCRAP := 1350.0

var t := T.new("flume_ways_out_test")
var hz := Engine.physics_ticks_per_second
var game: Game
var flow: Flow
var driver: Driver
var pressure: Pressure
var terrain: Terrain
var camera: ChaseCamera
var middle := Vector3.ZERO
var _hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	flow = game.flow
	game.ctx.calm = true
	flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	flow.press_start()
	flow.choose_class(1)
	await _frames(3)
	flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var warden: Warden = flow.warden
	terrain = game.ctx.terrain
	camera = game.camera
	driver = warden.mount_driver
	middle = driver.pressure.origin
	var events: GameEvents = game.ctx.events
	var _linked := events.player_hit.connect(func(_amount: float, _by: String) -> void:
		_hits += int(pressure.flooded()))
	var combat: Combat = game.ctx.spawner
	combat.strike(warden, "ram", 1.0)
	await _frames(3)
	driver.swing.phase = 2
	for speed: float in SPEEDS:
		await _ring(speed, REACTS, false)
		await _ring(speed, LATE, speed == SPEEDS[0])
	driver.swing.phase = 3
	for scrap: float in [0.0, HEAVY_SCRAP]:
		game.run.mass = scrap
		var slowest := 0.0
		var hits := 0
		for side: float in SIDES:
			for start: Array in STARTS:
				var seen: Array = await _flood(side, start[0], start[1], start[2])
				slowest = maxf(slowest, seen[0])
				hits += seen[1]
				if seen[1] > 0 or seen[0] > Pressure.RISE + HotFloor.FIRST_S - 0.15:
					print("  toward %.2f from %.0f m, way %d at %.0f m/s: dry after %.2f s, burnt %d" % [side, start[0], start[1], start[2], seen[0], seen[1]])
		var run_state: RunState = game.run
		var burns := Pressure.RISE + HotFloor.FIRST_S
		var _ok := t.check("weight %.1f: a ball that turns to the bank is dry before the flood burns" % run_state.heft(), slowest < burns and hits == 0,
			"%.2f s at the slowest of %.2f, %d burnt of %d" % [slowest, burns, hits, SIDES.size() * STARTS.size()])
	game.free()
	await physics_frame
	quit(t.verdict())


# Nothing is left of the case before.
func _fresh() -> void:
	pressure = Pressure.new()
	pressure.origin = middle
	driver.pressure = pressure


# The mark lies where the ball will be. It turns aside that much later, without braking.
func _ring(speed: float, late: float, boosts: bool) -> void:
	var ball: PlayerBall = game.player
	ball.source.hold = {"move": Vector2(0, 1)}
	ball.reset_to(terrain.drop_point(middle.x - 22.0, middle.z + 15.0, 1.05), Vector3.RIGHT * speed)
	camera.snap(Vector3.RIGHT)
	_fresh()
	var laid := -1
	var off := 0.0
	for tick in hz * 3:
		await _frames(1)
		if laid < 0 and pressure.warning > 0.0:
			laid = tick
		if laid < 0:
			continue
		if pressure.warning <= 0.0:
			break
		if tick >= laid + roundi(late * hz):
			ball.source.hold = {"move": Vector2(1, 0)}
			if boosts and tick == laid + roundi(late * hz):
				ball.source.hold["boost_pressed"] = true
		off = Vector2(ball.shown_position().x - pressure.strike.x, ball.shown_position().z - pressure.strike.z).length()
	var _ok := t.check("%.0f m/s, turned aside after %.1f s%s: out of the ring" % [speed, late, " with a boost" if boosts else ""], laid >= 0 and off > Pressure.RADIUS,
		"%.1f m from its middle, %.1f needed" % [off, Pressure.RADIUS])


# The seconds until the ball is dry for good, and how often it was burnt.
func _flood(side: float, far: float, toward: int, speed: float) -> Array:
	var ball: PlayerBall = game.player
	var bank := Vector3.RIGHT.rotated(Vector3.UP, side)
	var run := -bank * speed if toward == 1 else Vector3.UP.cross(bank) * speed
	ball.source.hold = {}
	ball.reset_to(terrain.drop_point(middle.x + bank.x * far, middle.z + bank.z * far, 1.05), run)
	# No mark is laid before the water has gone.
	_fresh()
	var world: World = game.world
	var activities: Activities = world.activities
	pressure.change(activities.pump_loop(middle))
	_hits = 0
	var wet := 0.0
	for tick in roundi((Pressure.RISE + HotFloor.FIRST_S + 0.1) * hz):
		var out: Vector3 = (ball.shown_position() - middle).slide(Vector3.UP)
		if tick >= roundi(REACTS * hz):
			ball.source.hold = {"move": Vector2(0, 1)}
			camera.snap(out.normalized())
		await _frames(1)
		if out.length() < Pressure.SHORE and out.x < Pressure.SILL and ball.shown_position().y - Tuning.RADIUS <= middle.y + Pressure.WATER_TOP:
			wet = float(tick + 1) / hz
	return [wet, _hits]
