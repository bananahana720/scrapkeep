extends SceneTree

# smoke: solo fixed-fps=90 timeout=600s
# The Warden of the Islands has no ropes left and no stones, so he throws nothing more. A pilot who turns away from him every
# time still has something to do: his open hand comes down before the ball again and again, never long apart. The fight is won
# as soon as he catches such a ball after all, at the latest when the pilot stops turning away. In the whole game, at 60, 90
# and 120 Hz.
# PLANT --plant-once -> [he is back before the ball soon]
# PLANT --plant-deaf -> [the fight is won]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const STAGE := 5
const MIDDLE := Vector3(0, 0, 520)
const LEAVES_S := 40.0
const TURNS_AT_M := 45.0
const LOW_M := 15.0
const LOOKS_M := 60.0
const SOON_S := 8.0
const WINS_S := 20.0

var t := T.new("isle_never_rams_test")
var _g
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null or _g.hud == null:
		await physics_frame
	_g.ctx.calm = true
	_g.flow.force_warden = true
	_g.player.source = _source
	_g.flow.press_start()
	_g.flow.choose_class(0)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _turns_away(hz)
	Engine.physics_ticks_per_second = 90
	quit(t.verdict())


func _turns_away(hz: int) -> void:
	_source.hold = {}
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_g.run.set_max_hp(99999.0)
	for i in hz:
		await physics_frame
	var hand = _g.flow.warden
	var driver = hand.mount_driver
	var line = _g.world.stone_line
	_g.player.reset_to(line.crossing() + Vector3.LEFT * 8.0, Vector3.RIGHT * 24.0)
	for i in hz:
		await physics_frame
		if not line.feeds():
			break
	t.check("the line is cut, %d Hz" % hz, not line.feeds())
	for i in 3:
		driver.gone[i] = true
	driver.hits = 2
	if T.plant_active("--plant-deaf"):
		driver.ram_mps = 1000.0
	_put(MIDDLE + Vector3(-60, 0, -60), Vector3.BACK)
	var alone := 0.0
	var longest := 0.0
	var offers := 0
	var thrown: int = driver.plucks + driver.stones
	for tick in roundi(hz * LEAVES_S):
		await physics_frame
		if driver.hits == 3:
			break
		var ball: Vector3 = _g.player.shown_position()
		var to: Vector3 = (hand.global_position - ball).slide(Vector3.UP)
		var way: Vector3 = _g.player.state.velocity.slide(Vector3.UP).normalized()
		var low: bool = hand.global_position.y - ball.y < LOW_M
		var now: bool = driver.open() and low and to.length() < TURNS_AT_M and to.dot(way) > 0.0
		offers += int(now and alone > 0.5)
		alone = 0.0 if now else alone + 1.0 / hz
		longest = maxf(longest, alone)
		if T.plant_active("--plant-once") and offers >= 1:
			driver.gone[0] = false
		if now:
			_put(ball, _way_off(ball, to))
		elif (ball - MIDDLE).slide(Vector3.UP).length() > 150.0:
			_put(ball, _way_off(ball, to))
	t.check("he throws nothing more, %d Hz" % hz, driver.plucks + driver.stones == thrown)
	t.check("he is back before the ball soon, %d Hz" % hz, offers >= 1 and longest <= SOON_S, "%d times, %.1f s at the longest" % [offers, longest])
	for tick in roundi(hz * WINS_S):
		if driver.hits == 3:
			break
		var ball: Vector3 = _g.player.shown_position()
		if (ball - MIDDLE).slide(Vector3.UP).length() > 150.0:
			_put(ball, (MIDDLE - ball).slide(Vector3.UP).normalized())
		await physics_frame
	t.check("the fight is won, %d Hz" % hz, driver.hits == 3)


# Of eight ways the one that leads best away from him and stays in the bowl.
func _way_off(ball: Vector3, to: Vector3) -> Vector3:
	var best := Vector3.BACK
	var least := INF
	for i in 8:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 8.0)
		var out := (ball + way * LOOKS_M - MIDDLE).slide(Vector3.UP).length()
		var cost := way.dot(to.normalized()) + maxf(0.0, out - 140.0) * 0.02
		if cost < least:
			least = cost
			best = way
	return best


func _put(at: Vector3, way: Vector3) -> void:
	_g.player.reset_to(Vector3(at.x, _g.ctx.terrain.height(at.x, at.z) + 2.0, at.z), way * 26.0)
