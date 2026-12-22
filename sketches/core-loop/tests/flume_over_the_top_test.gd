# smoke: solo timeout=240s fixed-fps=90 (swings over the pump's second mouth from six starts and smashes into it)
extends SceneTree

# The second round goes through the air: the wheel climbs, the line lifts the ball, the mouths tip up, and whoever lets
# go and smashes soon after falls in.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_over_the_top_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver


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
	for start: Vector2 in [Vector2(12.0, 24.0), Vector2(26.0, 16.0), Vector2(30.0, 24.0)]:
		for wait: float in [0.1, 0.2]:
			await _over(start.x, start.y, wait)
	await _wrong_way_stays_down()
	await _miss()
	game.free()
	await physics_frame
	quit(t.verdict())


# The pump in its second round, the ball `far` out and going round the way the pump turns, or against it.
func _begin(speed: float, far: float, right := true) -> void:
	var p = game.player
	p.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	game.ctx.spawner.strike(w, "ram", 400.0)
	await _frames(1)
	driver.swing.phase = 2
	driver.swing.turn = -1.0
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	var way := Vector3.UP.cross(out) * (1.0 if right else -1.0)
	var at: Vector3 = driver.pressure.origin + out * far + Vector3.UP * 1.05
	p.reset_to(at)
	await _frames(roundi(hz * 0.9))
	p.reset_to(at, way * speed)
	game.camera.snap(way)
	await _frames(2)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}


func _height() -> float:
	return game.player.shown_position().y - driver.pressure.origin.y


func _look_along() -> void:
	var v: Vector3 = game.player.planar_velocity()
	if v.length() > 3.0:
		game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-v.x, -v.z), deg_to_rad(200.0) / hz)


# Holds the line until the mouth is on it, then lets go. Says how high the ball came, or -1 when the line went first.
func _let_go() -> float:
	var top := 0.0
	for tick in hz * 4:
		await _frames(1)
		_look_along()
		top = maxf(top, _height())
		if not game.player.kit.hooked:
			return -1.0
		if driver.swing.ready() and absf(driver.booms.ahead()) < 0.08:
			game.player.source.hold = {"move": Vector2(0, 1)}
			game.player.source.press = {"harpoon_released": true}
			return top
	return -1.0


func _over(speed: float, far: float, wait: float) -> void:
	var case := "%.0f m/s from %.0f m, smash after %.1f s" % [speed, far, wait]
	await _begin(speed, far)
	var chunks: int = w.posture_model().chunks
	var top: float = await _let_go()
	t.check(case + ": the line lifts the ball", top > 4.0, "%.1f m" % top)
	t.check(case + ": the mouths look up", driver.booms.tip > 0.8, "%.2f" % driver.booms.tip)
	var cam: Camera3D = game.camera.cam
	var mouth: Vector3 = driver.core_point()
	var shown := cam.unproject_position(mouth) / Vector2(root.get_visible_rect().size)
	t.check(case + ": the mouth is in the picture", not cam.is_position_behind(mouth) and Rect2(0.05, 0.05, 0.9, 0.9).has_point(shown), str(shown))
	var took := -1.0
	for tick in roundi(hz * 1.5):
		if tick == roundi(wait * hz):
			game.player.source.hold = {"move": Vector2(0, 1), "brake_held": true}
		await _frames(1)
		if w.posture_model().chunks < chunks:
			took = float(tick) / hz
			break
	t.check(case + ": the ball falls in", took >= 0.0, "%.2f s" % took)


# Going round the wrong way lifts nobody: the wheel jams where it hangs.
func _wrong_way_stays_down() -> void:
	await _begin(18.0, 16.0, false)
	var top := 0.0
	for tick in hz * 2:
		await _frames(1)
		top = maxf(top, driver.swing.height())
	t.check("the wrong way the wheel stays down", top < 0.3, "%.2f m" % top)


# Whoever lets go and never smashes flies past, keeps rolling, and finds the mouth down on the floor again.
func _miss() -> void:
	await _begin(26.0, 16.0)
	var chunks: int = w.posture_model().chunks
	await _let_go()
	var least := INF
	for tick in roundi(hz * 2.8):
		await _frames(1)
		least = minf(least, game.player.planar_velocity().length())
	t.eq("no smash, no hit", w.posture_model().chunks, chunks)
	t.check("the ball keeps rolling", least > 5.0, "%.1f m/s" % least)
	t.check("the mouths come down again", driver.booms.tip < 0.2, "%.2f" % driver.booms.tip)
