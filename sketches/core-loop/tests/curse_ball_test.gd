# smoke: timeout=120s (a dark ball rolls the player's own line; its front bites, its back lifts a curse)
extends SceneTree
# guards: src/combat/curse_ball.gd meeting

const Combat := preload("res://src/combat/combat.gd")
const CurseBall := preload("res://src/combat/curse_ball.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

# `--plant-behind` lets it bite whoever it catches up, `--plant-stays` has it lift nothing.

const PILOT := 0
const TICK := 0.05
const SPEED := 20.0

var _t := T.new("curse_ball_test")
var _run: RunState
var _player: PlayerBall
var _curse: CurseBall
var _bites := 0


func _initialize() -> void:
	_what_a_meeting_is()
	_in_the_game.call_deferred()


func _what_a_meeting_is() -> void:
	var ahead := Vector3.FORWARD
	var roll := ahead * SPEED
	var rows := [
		["head on", ahead, roll, -roll, "bite"],
		["it catches up a slower ball", ahead, roll, ahead * 8.0, ""],
		["a ball that stands", ahead, roll, Vector3.ZERO, ""],
		["it sleeps where the player stood", ahead, ahead, -roll, ""],
		["across before it", Vector3(0.8, 0.0, -1.8), roll, Vector3.LEFT * SPEED, "bite"],
		["across just behind its teeth", Vector3(2.0, 0.0, -0.9), roll, Vector3.LEFT * SPEED, "break"],
		["across well behind it", Vector3(3.2, 0.0, 1.1), roll, Vector3.LEFT * SPEED, "break"],
		["past its teeth, the other way", Vector3(2.1, 0.0, -0.6), roll, -roll, ""],
		["it crosses a ball that drifts", ahead, roll, Vector3(8.0, 0.0, 1.0), ""],
		["far before it", ahead * 3.0, roll, -roll, ""],
		["across behind it, fast", Vector3(0.7, 0.0, 0.7), roll, Vector3.LEFT * 30.0 + roll, "break"],
		["straight from behind, faster", -ahead, roll, ahead * 32.0, "break"],
		["straight from behind, hardly faster", -ahead, roll, ahead * 24.0, ""],
		["along with it, one behind the other", -ahead, roll, roll, ""],
	]
	for row: Array in rows:
		var ball_way: Vector3 = row[3]
		# It counts as if the ball came towards it.
		if "--plant-behind" in OS.get_cmdline_user_args() and row[0] == rows[1][0]:
			ball_way = -ball_way
		var _ok := _t.eq(String(row[0]), CurseBall.meeting(row[1], row[2], ball_way), row[4])


func _in_the_game() -> void:
	var game := Measurement.MeasurementGame.new()
	game.test_mode = true
	root.add_child(game)
	while not game.ticked:
		await physics_frame
	Measurement.prepare(game, PILOT)
	_run = game.get("run")
	_player = game.get("player")
	var combat: Combat = game.get("combat")
	_curse = combat.curse_ball
	_curse.deal = func(_amount: float, _at: Vector3) -> void: _bites += 1
	var ctx: Object = game.get("ctx")
	ctx.set("calm", false)
	_roll(Vector3.FORWARD, 6.0)
	var _ok := _t.check("without a curse there is none", not _curse.live())
	var _stacks := _run.add_curse("altar", 2, "trade_pocket")
	if "--plant-stays" in OS.get_cmdline_user_args():
		var _wired := _run.curses_changed.connect(_put_back)
	_roll(Vector3.FORWARD, CurseBall.LAG_S - 0.5)
	_ok = _t.check("it takes its time", not _curse.live())
	_roll(Vector3.FORWARD, CurseBall.WARN_S + 1.0)
	_ok = _t.check("it rolls behind", _curse.live())
	var back := _player.ball_position().distance_to(_curse.where(CurseBall.LAG_S))
	_ok = _t.near("as far behind as the time says", back, SPEED * CurseBall.LAG_S, 2.5)
	_roll(Vector3.BACK, 3.0)
	_ok = _t.eq("turned round into its front: one bite", _bites, 1)
	_ok = _t.eq("and no curse lifted", _run.curse_stacks(), 2)
	_ok = _t.check("then it is gone for a while", not _curse.live())
	_roll(Vector3.FORWARD, CurseBall.REST_S + CurseBall.LAG_S + CurseBall.WARN_S + 1.0)
	_stand(CurseBall.LAG_S + 1.0)
	_ok = _t.eq("it comes to rest on a ball that stands, and hurts nobody", _bites, 1)
	_ok = _t.check("it is still there", _curse.live())
	_roll(Vector3.RIGHT, CurseBall.LAG_S + 0.6)
	_catch_its_back()
	_ok = _t.eq("its back was hit: one curse less", _run.curse_stacks(), 1)
	_ok = _t.eq("without a bite", _bites, 1)
	quit(_t.verdict())


func _put_back(stacks: int, key: String) -> void:
	if stacks < 2:
		var _again := _run.add_curse(key, 1, "trade_pocket")


func _roll(way: Vector3, seconds: float) -> void:
	for i in roundi(seconds / TICK):
		_go(_player.ball_position() + way * SPEED * TICK, way * SPEED)


func _stand(seconds: float) -> void:
	for i in roundi(seconds / TICK):
		_go(_player.ball_position(), Vector3.ZERO)


# Set down behind it, and after it half as fast again. Its own line is long enough for that.
func _catch_its_back() -> void:
	for i in 40:
		if not _curse.live():
			return
		var there := _curse.where(CurseBall.LAG_S)
		var way := (_curse.where(CurseBall.LAG_S - 0.1) - there).normalized()
		_go(there - way * maxf(0.5, 6.0 - i * 0.5), way * SPEED * 1.6)


func _go(to: Vector3, moves: Vector3) -> void:
	_player.body().global_position = to
	_player.state.velocity = moves
	_curse.step(TICK)
