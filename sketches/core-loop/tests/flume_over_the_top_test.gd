# smoke: solo timeout=240s fixed-fps=90 (swings over the pump's second mouth from six starts and smashes into it)
extends SceneTree

# The second round goes through the air: the wheel climbs, the line lifts the ball, the mouths tip up, and whoever lets
# go and smashes soon after falls in.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")


# A horn that stays on its ring. The real one leans out to every ball thrown at it, so only with this one is there a miss.
class StillHorn extends "res://src/combat/flume_booms.gd":
	func catch(_dt: float, _ball: Vector3, _motion: Vector3, _falls: float) -> bool:
		return false


var t := T.new("flume_over_the_top_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver
var still := false
# How long each part of the pump has been out of the picture without a break, and the longest it ever was.
var _blind := {}
var _longest := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		if not _blind.is_empty():
			_watch()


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
	await _miss(26.0, 16.0, false)
	for start: Vector2 in [Vector2(12.0, 24.0), Vector2(26.0, 16.0)]:
		await _miss(start.x, start.y, true)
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
	if still:
		driver.booms = StillHorn.new()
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


func _begin_watch() -> void:
	_blind = {"body": 0.0, "wheel": 0.0, "mouth": 0.0, "any": 0.0}
	_longest = _blind.duplicate()


# What of the pump the picture shows: its middle from foot to neck, the wheel, the mouth the ball is meant for.
func _watch() -> void:
	var middle: Vector3 = driver.pressure.origin
	var shows := {
		"body": [1.0, 4.0, 8.0].any(func(up: float) -> bool: return _shown(middle + Vector3.UP * up)),
		"wheel": _shown(driver.grip_point()),
		"mouth": _shown(middle + driver.booms.mouth()),
	}
	shows["any"] = shows.values().any(func(seen: bool) -> bool: return seen)
	for part: String in _blind:
		_blind[part] = 0.0 if shows[part] else _blind[part] + 1.0 / hz
		_longest[part] = maxf(_longest[part], _blind[part])


func _shown(at: Vector3) -> bool:
	var cam: Camera3D = game.camera.cam
	return not cam.is_position_behind(at) and root.get_visible_rect().has_point(cam.unproject_position(at))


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


# Whoever misses the mouth flies past, off the drum's wall and back toward the middle. Straight into the wall the
# ball is slow for the moment of the bounce, no longer,
# and finds the mouth down on the floor again. On the line some part of the pump is always in the picture.
func _miss(speed: float, far: float, looks_back: bool) -> void:
	var case := "%.0f m/s from %.0f m, no smash%s" % [speed, far, ", looking back" if looks_back else ""]
	still = true
	await _begin(speed, far)
	still = false
	var chunks: int = w.posture_model().chunks
	_begin_watch()
	await _let_go()
	t.check(case + ": on the line the pump stays in the picture", _longest["any"] < 0.1, str(_longest))
	_begin_watch()
	var least := INF
	var slow := 0
	var slowest := 0
	var furthest := 0.0
	var out := 0.0
	for tick in roundi(hz * 2.8):
		var back: Vector3 = driver.pressure.origin - game.player.shown_position()
		if looks_back and tick > hz * 0.4:
			game.camera.yaw = rotate_toward(game.camera.yaw, atan2(-back.x, -back.z), deg_to_rad(200.0) / hz)
		var was: Vector3 = game.player.shown_position()
		await _frames(1)
		out = Vector2(back.x, back.z).length()
		furthest = maxf(furthest, out)
		# Falling down the wall is moving too.
		var speed_now: float = game.player.shown_position().distance_to(was) * hz
		least = minf(least, speed_now)
		slow = slow + 1 if speed_now < 5.0 else 0
		slowest = maxi(slowest, slow)
	if looks_back:
		t.check(case + ": one look back shows the pump again", _longest["any"] < 0.7, str(_longest))
		t.check(case + ": the ball is on its way back", out < furthest - 3.0, "%.1f m out, now %.1f m" % [furthest, out])
	_blind = {}
	t.eq(case + ": no hit", w.posture_model().chunks, chunks)
	t.check(case + ": the ball keeps rolling", slowest < hz * 0.4, "%.2f s under 5 m/s, least %.1f m/s" % [float(slowest) / hz, least])
	t.check(case + ": the mouths come down again", driver.booms.tip < 0.2, "%.2f" % driver.booms.tip)
