# smoke: solo timeout=300s fixed-fps=90 args=--table=park (hangs on the pump's wheel and backs away from it under its red marks)
extends SceneTree

# Two things a fresh player read wrong at the Flume's Warden. On the line the arrows out of a red mark point the way the
# pull asks for, and whoever follows them half a second late is out before the water comes. And a mark is laid only where
# the picture shows it, also for a ball that backs away while the player looks at the pump.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Combat := preload("res://src/combat/combat.gd")
const Warden := preload("res://src/combat/warden.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const Activities := preload("res://src/world/activities.gd")
const World := preload("res://src/world/world.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const Flood := preload("res://src/presentation/flume_flood.gd")
const T := preload("res://tests/support/t.gd")
const REACTS := 0.5
const FAR := 22.0

var t := T.new("flume_held_marks_test")
var hz := Engine.physics_ticks_per_second
var game: Game
var flow: Flow
var warden: Warden
var driver: Driver
var terrain: Terrain
var camera: ChaseCamera
var middle := Vector3.ZERO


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
	warden = flow.warden
	terrain = game.ctx.terrain
	camera = game.camera
	driver = warden.mount_driver
	middle = driver.pressure.origin
	var combat: Combat = game.ctx.spawner
	combat.strike(warden, "ram", 1.0)
	await _frames(3)
	driver.swing.phase = 2
	for turn: float in [1.0, -1.0]:
		for speed: float in [2.0, 10.0]:
			for heavy: float in [0.0, 1350.0]:
				await _hangs(turn, speed, heavy)
	await _heats()
	for speed: float in [8.0, 14.0, 22.0]:
		await _backs_away(speed)
	game.free()
	await physics_frame
	quit(t.verdict())


# Nothing is left of the marks before.
func _fresh() -> Pressure:
	var pressure := Pressure.new()
	pressure.origin = middle
	driver.pressure = pressure
	return pressure


# On the line, going the wrong way round, as a mark is laid.
func _hangs(turn: float, speed: float, scrap: float) -> void:
	var what := "turn %+.0f, %.0f m/s the wrong way, weight %.0f" % [turn, speed, scrap]
	var ball: PlayerBall = game.player
	game.run.mass = scrap
	ball.source.hold = {}
	driver.swing.turn = turn
	driver.swing.return_left = 0.0
	var start: Vector3 = terrain.drop_point(middle.x - FAR, middle.z, 1.05)
	var right_way := Vector3(0.0, 0.0, -turn)
	ball.reset_to(start)
	await _frames(hz)
	ball.reset_to(start, -right_way * speed)
	camera.snap(Vector3.RIGHT)
	await _frames(1)
	ball.grapple_to(driver.grip_point(), Vector3.UP, warden)
	ball.source.hold = {"harpoon_held": true}
	var pressure: Pressure = _fresh()
	# The mark of the case before leaves the floor.
	await _frames(2)
	pressure.strike = terrain.drop_point(ball.shown_position().x, ball.shown_position().z, 0.0)
	pressure.warning = Pressure.WARN
	var agrees := 1.0
	var forward := 1.0
	var arrows := 0
	var off := 0.0
	var held := true
	var fight: Combat = game.combat
	var near_miss: NearMiss = fight.near_miss
	for tick in roundi(Pressure.WARN * hz) - 1:
		var out: Dictionary = near_miss.escape()
		var ways: Vector3 = out.get("dir", Vector3.ZERO)
		if tick > 3 and ways != Vector3.ZERO and ball.kit.hooked:
			arrows += 1
			agrees = minf(agrees, ways.dot(driver.held_pull(warden)["round"]))
			var out_from := (ball.shown_position() - pressure.origin).slide(Vector3.UP).normalized()
			forward = minf(forward, ways.dot(Vector3(-out_from.z, 0.0, out_from.x) * turn))
		if tick >= roundi(REACTS * hz) and ways != Vector3.ZERO:
			camera.snap(ways)
			ball.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
		await _frames(1)
		held = held and ball.kit.hooked
		off = (ball.shown_position() - pressure.strike).slide(Vector3.UP).length()
	var _ok := t.check(what + ": the arrows point the way the pull asks for", arrows > floori(hz / 4.0) and agrees > 0.95, "%d ticks, %.2f" % [arrows, agrees])
	_ok = t.check(what + ": and that is the way that winds", forward > 0.5, "%.2f" % forward)
	_ok = t.check(what + ": whoever follows them is out in time", off > Pressure.RADIUS, "%.1f m from the middle, on the line %s" % [off, held])
	ball.source.hold = {}
	await _frames(floori(hz / 2.0))


# The flood shows where dry ground begins from its first drop, and all of the water changes half a second before it burns.
func _heats() -> void:
	driver.swing.phase = 3
	var player: PlayerBall = game.player
	player.reset_to(terrain.drop_point(middle.x - 38.0, middle.z, 1.05))
	game.player.source.hold = {}
	var pressure := _fresh()
	var world: World = game.world
	var activities: Activities = world.activities
	pressure.change(activities.pump_loop(middle))
	await _frames(3)
	var shore: MeshInstance3D = game.find_child("Shore", true, false)
	var _ok := t.check("the red shore is lit from the first drop", shore != null and shore.is_visible_in_tree())
	var early := 0.0
	var least := 1.0
	var burn := Pressure.RISE + HotFloor.FIRST_S
	for tick in hz * 6:
		var s: float = pressure.surge.elapsed
		if s < Pressure.RISE - 1.0 or s > Pressure.RISE + Pressure.FLOOD + 0.3:
			early = maxf(early, Flood.boils(pressure))
		elif s >= burn - 0.5 and s <= Pressure.RISE + Pressure.FLOOD:
			least = minf(least, Flood.boils(pressure))
		await _frames(1)
	_ok = t.check("the water boils from half a second before the first burn to the last", least > 0.95, "%.2f" % least)
	_ok = t.check("and is quiet before and after", early == 0.0 and not shore.visible, "%.2f" % early)
	driver.swing.phase = 2


# The picture looks at the pump, the ball rolls away from it, toward the lens.
func _backs_away(speed: float) -> void:
	var ball: PlayerBall = game.player
	game.run.mass = 0.0
	ball.reset_to(terrain.drop_point(middle.x - 12.0, middle.z + 6.0, 1.05), Vector3.LEFT * speed)
	ball.source.hold = {"move": Vector2(0, -1)}
	camera.snap(Vector3.RIGHT)
	var pressure: Pressure = _fresh()
	for tick in hz * 3:
		await _frames(1)
		if pressure.warning > 0.0:
			break
	var lens: Camera3D = root.get_viewport().get_camera_3d()
	var _ok := t.check("backing away at %.0f m/s: the mark is laid in the picture" % speed, pressure.warning > 0.0 and lens.is_position_in_frustum(pressure.strike),
		"%.0f m from the ball" % (pressure.strike - ball.shown_position()).slide(Vector3.UP).length())
	await _frames(roundi(Pressure.WARN * hz))
	_ok = t.check("backing away at %.0f m/s: it is left behind" % speed, (ball.shown_position() - pressure.strike).slide(Vector3.UP).length() > Pressure.RADIUS)
	await _frames(hz)
