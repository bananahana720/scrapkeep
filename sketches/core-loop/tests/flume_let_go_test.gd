# smoke: solo timeout=240s fixed-fps=90 (swings round the pump in its first round and lets go on the mark)
extends SceneTree

# Letting go while the mark is on the mouth has to carry the ball in: at the first sign of it and well after, with
# forward held and the view still turning after the ball.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
# The view follows the ball's way with this delay, in seconds.
const LAG := 0.4
# The ball's middle has to pass this near to the middle of the mouth, well inside its lip.
const INSIDE := 3.5
var t := T.new("flume_let_go_test")
var hz := Engine.physics_ticks_per_second
var game


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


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
	for wait: float in [0.0, 0.35]:
		await _let_go(0.0, 13.0, 1.0, 18.0, wait)
		await _let_go(2.0, 18.0, -1.0, 25.0, wait)
		await _let_go(4.0, 26.0, 1.0, 32.0, wait)
	game.free()
	await physics_frame
	quit(t.verdict())


func _let_go(from: float, speed: float, side: float, far: float, wait: float) -> void:
	var case := "%.0f m/s from %.0f m, %.2f s after the first sign" % [speed, far, wait]
	var p = game.player
	p.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	var driver = w.mount_driver
	var booms = driver.booms
	var middle: Vector3 = driver.pressure.origin
	var out := Vector3.RIGHT.rotated(Vector3.UP, from)
	var way := Vector3.UP.cross(out) * side
	var start: Vector3 = middle + out * far
	start.y = game.ctx.terrain.height(start.x, start.z) + 1.05
	p.reset_to(start)
	await _frames(roundi(hz * 1.1))
	p.reset_to(start, way * speed)
	game.camera.snap(way)
	await _frames(1)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	var view := way
	var sign_at := -1
	var let := -1
	var beside := INF
	var marks := 0
	var warned := 0.0
	for tick in hz * 9:
		await _frames(1)
		marks += int(warned == 0.0 and driver.pressure.warning > 0.0 and (let < 0 or tick < let + hz * 0.5))
		warned = driver.pressure.warning
		game.run.hp = game.run.max_hp
		var v: Vector3 = p.planar_velocity()
		if v.length() > 3.0:
			view = view.slerp(v.normalized(), 1.0 - exp(-1.0 / (hz * LAG)))
			game.camera.yaw = atan2(-view.x, -view.z)
		if w.posture_model().chunks < 3 or (let >= 0 and tick > let + hz * 1.4):
			break
		if let >= 0:
			var to: Vector3 = p.shown_position() - middle - booms.mouth()
			beside = absf(Vector2(v.x, v.z).normalized().cross(Vector2(to.x, to.z)))
		elif sign_at < 0:
			sign_at = tick if driver.swing.ready() and absf(booms.ahead()) <= booms.ON_LINE else -1
		if let < 0 and sign_at >= 0 and tick >= sign_at + roundi(wait * hz):
			let = tick
			p.source.hold = {"move": Vector2(0, 1)}
			p.source.press = {"harpoon_released": true}
	print("  %s: the sign comes after %.1f s, let go after %.1f s" % [case, float(sign_at) / hz, float(let) / hz])
	t.check(case + ": the sign comes", sign_at >= 0)
	t.eq(case + ": the ball flies in", w.posture_model().chunks, 2)
	t.eq(case + ": no mark begins on the way", marks, 0)
	t.check(case + ": and not by a hair", beside < INSIDE, "%.1f m beside the middle" % beside)
