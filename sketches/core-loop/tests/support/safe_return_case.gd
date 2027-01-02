extends SceneTree
# What the safe_return_*_test files share: a real game, a solid block on the place a ball is set back to, and a ball that is
# thrown out and followed until it has come back beside the block, as fast as before, and rolled away.

const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

const SPEED := 15.0
const BLOCK_R := 3.0
const ROLLS_M := 8.0
const BACK_S := 1.0
const ROLL_S := 1.4

var _t: T
var _game: Game
var _flow: Flow
var _ball: PlayerBall
var _block: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _suite() -> String:
	return ""


func _table() -> String:
	return "park"


func _cases() -> void:
	await physics_frame


func _run() -> void:
	_t = T.new(_suite())
	if _t.refused:
		return
	await _start(_table())
	await _cases()
	_game.free()
	quit(_t.verdict())


func _start(table: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = table
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_flow = _game.flow
	_ball = _game.player
	_game.ctx.calm = true
	_ball.source = Intent.Scripted.new()
	Harness.boot(_game)
	var run: RunState = _game.run
	run.set_max_hp(100000.0)


# Throws the ball to `from`, outwards, and follows it until ROLL_S after the game has set it back.
func _back(label: String, taken: Vector3, from: Vector3, out: Vector3) -> void:
	_ball.reset_to(from, out * SPEED)
	var at := await _returned(from)
	if not _t.check("%s: it is set back" % label, at.is_finite(), str(at)):
		return
	var speed: float = _ball.planar_velocity().length()
	if taken.is_finite():
		var gap := Vector2(at.x - taken.x, at.z - taken.z).length() - BLOCK_R
		var _a := _t.check("%s: beside the block" % label, gap >= 1.0, "%.2f m between them" % gap)
	var _b := _t.check("%s: as fast as before" % label, absf(speed - SPEED) < 1.5, "%.2f m/s" % speed)
	var far := 0.0
	for i in roundi(ROLL_S * Engine.physics_ticks_per_second):
		await physics_frame
		var now: Vector3 = _ball.ball_position()
		far = maxf(far, Vector2(now.x - at.x, now.z - at.z).length())
	var _c := _t.check("%s: and it rolls away" % label, far >= ROLLS_M, "%.1f m" % far)


# Where the ball is right after it was set back, or INF.
func _returned(from: Vector3) -> Vector3:
	var before := from
	for i in roundi(BACK_S * Engine.physics_ticks_per_second):
		await physics_frame
		var now: Vector3 = _ball.ball_position()
		if now.distance_to(before) > 5.0 and i > 0 or now.distance_to(from) > 8.0:
			return now
		before = now
	return Vector3.INF


func _lay_block(at: Vector3) -> void:
	_block = StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var post := CylinderShape3D.new()
	post.radius = BLOCK_R
	post.height = 14.0
	holder.shape = post
	_block.add_child(holder)
	root.add_child(_block)
	_block.global_position = at
	await physics_frame
	await physics_frame


func _drop_block() -> void:
	_block.free()
