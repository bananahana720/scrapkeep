# smoke: solo timeout=300s fixed-fps=90 args=--table=park (hangs on the pump's wheel and backs away from it under its red marks)
extends SceneTree

# Two things a fresh player read wrong at the Flume's Warden. On the line the arrows out of a red mark point the way the
# pull asks for, and whoever follows them half a second late is out before the water comes. And a mark is laid only where
# the picture shows it, also for a ball that backs away while the player looks at the pump.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pressure := preload("res://src/combat/flume_pressure.gd")
const T := preload("res://tests/support/t.gd")
const REACTS := 0.5
const FAR := 22.0

var t := T.new("flume_held_marks_test")
var hz := Engine.physics_ticks_per_second
var game
var warden
var driver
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
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	warden = game.flow.warden
	driver = warden.mount_driver
	middle = driver.pressure.origin
	game.ctx.spawner.strike(warden, "ram", 1.0)
	await _frames(3)
	driver.swing.phase = 2
	for turn: float in [1.0, -1.0]:
		for speed: float in [2.0, 10.0]:
			for heavy: float in [0.0, 1350.0]:
				await _hangs(turn, speed, heavy)
	for speed: float in [8.0, 14.0, 22.0]:
		await _backs_away(speed)
	game.free()
	await physics_frame
	quit(t.verdict())


# On the line, going the wrong way round, as a mark is laid.
func _hangs(turn: float, speed: float, scrap: float) -> void:
	var what := "turn %+.0f, %.0f m/s the wrong way, weight %.0f" % [turn, speed, scrap]
	var ball = game.player
	game.run.mass = scrap
	ball.source.hold = {}
	driver.swing.turn = turn
	driver.swing.return_left = 0.0
	var start: Vector3 = game.ctx.terrain.drop_point(middle.x - FAR, middle.z, 1.05)
	var right_way := Vector3(0.0, 0.0, -turn)
	ball.reset_to(start)
	await _frames(hz)
	ball.reset_to(start, -right_way * speed)
	game.camera.snap(Vector3.RIGHT)
	await _frames(1)
	ball.grapple_to(driver.grip_point(), Vector3.UP, warden)
	ball.source.hold = {"harpoon_held": true}
	await _frames(2)
	var pressure = driver.pressure
	pressure.surge = null
	pressure._rest = 0.0
	pressure.strike = game.ctx.terrain.drop_point(ball.shown_position().x, ball.shown_position().z, 0.0)
	pressure.warning = Pressure.WARN
	var agrees := 1.0
	var arrows := 0
	var off := 0.0
	var held := true
	for tick in roundi(Pressure.WARN * hz) - 1:
		var out: Dictionary = game.combat.near_miss.escape()
		var ways: Vector3 = out.get("dir", Vector3.ZERO)
		if tick > 3 and ways != Vector3.ZERO and ball.kit.hooked:
			arrows += 1
			agrees = minf(agrees, ways.dot(driver.held_pull(warden)["round"]))
		if tick >= roundi(REACTS * hz) and ways != Vector3.ZERO:
			game.camera.snap(ways)
			ball.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
		await _frames(1)
		held = held and ball.kit.hooked
		off = (ball.shown_position() - pressure.strike).slide(Vector3.UP).length()
	t.check(what + ": the arrows point the way the pull asks for", arrows > hz / 4 and agrees > 0.95, "%d ticks, %.2f" % [arrows, agrees])
	t.check(what + ": whoever follows them is out in time", off > Pressure.RADIUS, "%.1f m from the middle, on the line %s" % [off, held])
	ball.source.hold = {}
	await _frames(hz / 2)


# The picture looks at the pump, the ball rolls away from it, toward the lens.
func _backs_away(speed: float) -> void:
	var ball = game.player
	game.run.mass = 0.0
	ball.reset_to(game.ctx.terrain.drop_point(middle.x - 12.0, middle.z + 6.0, 1.05), Vector3.LEFT * speed)
	ball.source.hold = {"move": Vector2(0, -1)}
	game.camera.snap(Vector3.RIGHT)
	driver.pressure.warning = 0.0
	driver.pressure._rest = 0.0
	driver.pressure._cool = 0.0
	for tick in hz * 3:
		await _frames(1)
		if driver.pressure.warning > 0.0:
			break
	var lens: Camera3D = root.get_viewport().get_camera_3d()
	var pressure = driver.pressure
	t.check("backing away at %.0f m/s: the mark is laid in the picture" % speed, pressure.warning > 0.0 and lens.is_position_in_frustum(pressure.strike),
		"%.0f m from the ball" % (pressure.strike - ball.shown_position()).slide(Vector3.UP).length())
	await _frames(roundi(Pressure.WARN * hz))
	t.check("backing away at %.0f m/s: it is left behind" % speed, (ball.shown_position() - pressure.strike).slide(Vector3.UP).length() > Pressure.RADIUS)
	await _frames(hz)
