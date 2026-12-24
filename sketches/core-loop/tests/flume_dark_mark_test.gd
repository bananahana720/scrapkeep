# smoke: solo timeout=300s fixed-fps=60 (looks at the pump's dark wheel, and hangs on it the wrong way round)
extends SceneTree

# While a pull on the wheel would do nothing, the hold mark stops asking for it: its ring is empty, its key is dim, and it says
# to wait only where waiting helps. The same while the ball swings the wrong way round, and there it is steady.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const RATES := [60, 90, 120]
const FAR := 18.0
const SPEED := 13.0
const LAG := 0.4
# When the dark mark may come and go after the swing changed, in seconds.
const COMES := Vector2(0.25, 0.42)
const GOES := Vector2(0.12, 0.32)
var t := T.new("flume_dark_mark_test")
var game
var w
var driver
var hz := 60
# Where the camera looks: along the ball's way or at the pump.
var view := "chase"


func _initialize() -> void:
	_run.call_deferred()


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
	for rate: int in RATES:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await _looks_at_it()
		for right: float in [1.0, -1.0]:
			await _wrong_way(right)
		await _burns_through()
	game.free()
	await physics_frame
	quit(t.verdict())


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		if driver != null:
			driver.pressure.warning = 0.0
			var v: Vector3 = game.player.planar_velocity()
			var to: Vector3 = (driver.pressure.origin - game.player.shown_position()) * Vector3(1, 0, 1)
			var way: Vector3 = {"pump": to, "chase": v}[view]
			if way.length() > 3.0:
				var now: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw).slerp(way.normalized(), 1.0 - exp(-1.0 / (hz * LAG)) if view == "chase" else 1.0)
				game.camera.yaw = atan2(-now.x, -now.z)


func _mark() -> Dictionary:
	return game.hud.key_glyphs.pull_mark()


func _words() -> Array:
	return Array(game.hud.key_glyphs.drawn_words())


func _begin() -> void:
	driver = null
	view = "chase"
	game.player.source.hold = {}
	game.player.release_grapple()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	var at: Vector3 = driver.pressure.origin + Vector3.RIGHT * FAR
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.05
	game.player.reset_to(at)
	await _frames(roundi(hz * 1.1))
	driver.swing.phase = 2
	game.player.reset_to(at)


func _looks_at_it() -> void:
	await _begin()
	driver.swing.return_left = 2.0
	await _gaze(1.0)
	var mark := _mark()
	t.check("the wheel is up and comes back: the mark is dark and empty", not w.harpoon_anchor and mark.get("dark", false) and mark["ring"] == 0.0,
			"%d Hz: %s" % [hz, mark])
	t.eq("the wheel is up and comes back: it asks to wait (%d Hz)" % hz, _words(), [KeyGlyphs.PULL_WAIT])
	driver.swing._wait_for_ride = true
	driver.swing.phase = 3
	await _gaze(0.2)
	mark = _mark()
	t.check("nothing brings it back but the ball: dark, and no word", mark.get("dark", false) and _words().is_empty(), "%d Hz: %s %s" % [hz, mark, _words()])
	driver.swing._wait_for_ride = false
	driver.swing.phase = 2
	driver.swing.return_left = 0.0
	await _gaze(0.3)
	mark = _mark()
	t.check("lit again: the mark asks to hold", not mark.is_empty() and not mark["dark"] and _words() == [KeyGlyphs.PULL_WORD], "%d Hz: %s %s" % [hz, mark, _words()])


# The ball stands and the aim stays on the wheel.
func _gaze(seconds: float) -> void:
	view = "pump"
	var at: Vector3 = game.player.shown_position()
	for tick in roundi(hz * seconds):
		game.player.reset_to(at)
		var way: Vector3 = game.camera.aim_origin().direction_to(w.global_position)
		game.camera.snap((way * Vector3(1, 0, 1)).normalized(), asin(way.y))
		await _frames(1)


# On the line, with the ball going round so that `right` is where the pump winds.
func _hang(right: float) -> void:
	await _begin()
	var p = game.player
	p.reset_to(p.shown_position(), Vector3.FORWARD * -right * SPEED)
	game.camera.snap(Vector3.FORWARD * -right)
	await _frames(1)
	p.grapple_to(driver.grip_point(), Vector3.UP, w)
	p.source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	await _frames(1)


func _spin() -> float:
	var out: Vector3 = game.player.shown_position() - driver.pressure.origin
	var v: Vector3 = game.player.planar_velocity()
	return Vector2(out.x, out.z).normalized().cross(Vector2(v.x, v.z))


# Nobody lets go of the finished pull and the line burns through: the mark ends grey, as after any lost pull.
func _burns_through() -> void:
	await _hang(1.0)
	for tick in hz * 12:
		if driver.swing.ready() or not driver.swing.hooked:
			break
		await _frames(1)
	var ready: bool = driver.swing.ready()
	for tick in hz * 3:
		if not game.player.kit.hooked:
			break
		await _frames(1)
	await _frames(2)
	var mark := _mark()
	t.check("the line burns through: the mark is grey and runs empty", ready and not game.player.kit.hooked and mark.get("lost", false)
			and mark["ring"] < 1.0, "%d Hz: %s" % [hz, mark])
	await _frames(hz)
	mark = _mark()
	t.check("the line burns through: then it is gone, or stands ready for the next pull", mark.is_empty() or mark["ring"] == 0.0, "%d Hz: %s" % [hz, mark])


# How long until the mark is dark, or lit again.
func _until(there: bool) -> float:
	for tick in hz:
		if _mark().get("dark", false) == there:
			return float(tick) / hz
		await _frames(1)
	return INF


func _wrong_way(right: float) -> void:
	var case := "%d Hz, right way %+.0f" % [hz, right]
	await _hang(right)
	driver.swing.turn = -signf(_spin())
	var took := await _until(true)
	t.check("the wrong way round: the mark goes dark", took >= COMES.x and took <= COMES.y, "%s: %.2f s" % [case, took])
	var mark := _mark()
	t.check("the wrong way round: the ring is grey and empties", mark.get("dark", false) and mark["ring"] < 0.05, "%s: %s" % [case, mark])
	var flips := 0
	var last: bool = mark.get("dark", false)
	for tick in roundi(hz * 0.8):
		await _frames(1)
		var now: bool = _mark().get("dark", false)
		flips += int(now != last)
		last = now
	t.check("the wrong way round: it stands still", flips == 0 and last, "%s: %d changes in 0.8 s, spin %.1f" % [case, flips, _spin()])
	driver.swing.turn = signf(_spin())
	took = await _until(false)
	t.check("the right way round: it is lit", took >= GOES.x and took <= GOES.y, "%s: %.2f s" % [case, took])
	driver.pulls_done = 0
	await _frames(2)
	mark = _mark()
	t.check("the right way round: the mark asks for the pull again", not mark.is_empty() and not mark["dark"] and not _words().is_empty(), "%s: %s %s" % [case, mark, _words()])
