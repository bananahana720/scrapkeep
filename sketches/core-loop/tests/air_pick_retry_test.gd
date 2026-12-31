extends SceneTree
# smoke: fixed-fps=90

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

# An upgrade is earned with the ball in the air and waits for the ground. A try again before the ball lands keeps what
# the run has earned, so the upgrade is given at the first landing, and only once. The same after Continue.

const RATES := [60, 90, 120]

var _t := T.new("air_pick_retry_test")
var _c


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for closed in [false, true]:
			await _earn(hz, closed)
	quit(_t.verdict())


func _earn(hz: int, closed: bool) -> void:
	var tag := "%d Hz%s: " % [hz, ", closed and continued" if closed else ""]
	_c = Continued.new(self, "air_pick_retry_test")
	await _c.start(1, 1, 7)
	await _landed()
	var before: int = _allowed()
	var game = _c.game
	var was: int = game.run.heft_class()
	game.player.reset_to(game.player.ball_position() + Vector3.UP * 30.0, Vector3.ZERO)
	await _c.ticks(3)
	for i in 1000:
		if game.run.heft_class() > was:
			break
		game.run.add_scrap(10, game.player.ball_position())
	_t.check(tag + "a class higher in the air, and the upgrade waits", game.run.heft_class() > was and _allowed() == before, "%d upgrades, before %d" % [_allowed(), before])
	game.flow.retry_stage()
	if closed:
		_t.check(tag + "Continue goes on", await _c.again())
	await _landed()
	_t.eq(tag + "the upgrade is given on the ground", _allowed(), before + 1)
	await _c.ticks(hz)
	_t.eq(tag + "and only once", _allowed(), before + 1)
	_c.close()


func _allowed() -> int:
	return _c.game.player.tree.allowed


func _landed() -> void:
	for i in 20 * Engine.physics_ticks_per_second:
		await physics_frame
		if _c.game.player.state.grounded:
			break
	await _c.ticks(3)
