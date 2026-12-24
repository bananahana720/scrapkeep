extends SceneTree

# smoke: fixed-fps=90

# Every way back into a fight, each with something solid on the place the ball is set back to: the ball comes back beside it,
# keeps its speed and rolls away. All real fights, real physics. The one ramp of a climb needs no block, its foot is one.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Arena := preload("res://src/boss/arena.gd")
const ClockHand := preload("res://src/boss/mind_clock_hand.gd")
const T := preload("res://tests/support/t.gd")

const SPEED := 15.0
const BLOCK_R := 3.0
const ROLLS_M := 8.0
const BACK_S := 1.0
const ROLL_S := 1.4

var _t := T.new("safe_return_callers_test")
var _game
var _block: StaticBody3D


func _initialize() -> void:
	_run()


func _run() -> void:
	await _start("")
	await _brindle()
	await _waking()
	await _mind()
	_game.free()
	await process_frame
	await _start("beyond")
	await _great()
	_game.free()
	quit(_t.verdict())


func _start(table: String) -> void:
	_game = Game.new()
	_game.test_mode = true
	if table != "":
		_game.table = table
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	Harness.boot(_game)
	_game.run.set_max_hp(100000.0)


func _brindle() -> void:
	Harness.enter_world(_game, 1)
	await physics_frame
	var boss = _game.ctx.boss
	var mid: Vector3 = boss.arena.global_position
	var out := Arena.dir(2.0)
	var place: Vector3 = boss.arena.point_at(2.0, 50.0, 2.0)
	await _lay_block(place)
	await _back("the first boss, over the rim", place, mid + out * 70.0 + Vector3.UP * 12.0, out)
	await _back("the first boss, through the floor", place, boss.arena.point_at(2.0, 50.0) + Vector3.DOWN * 14.0, out)
	_drop_block()
	for side: float in [1.0, -1.0]:
		var along := Arena.tangent(2.0) * side
		var from := mid + out * 70.0 + Vector3.UP * 12.0
		_game.player.reset_to(from, (out + along).normalized() * SPEED)
		await _returned(from)
		var going: Vector3 = _game.player.planar_velocity()
		_t.check("the first boss: it rolls on round the bowl the way it was going, %+d" % side,
			going.normalized().dot(along) > 0.97 and absf(going.length() - SPEED) < 1.5, str(going))
	boss.exit_arena()


func _waking() -> void:
	Harness.enter_world(_game, 2)
	await physics_frame
	var boss = Harness.module(_game, 2)
	var mid: Vector3 = boss.pad.global_position
	var place: Vector3 = Vector3(mid.x, boss.floor_y() + 12.0, mid.z) + Vector3.RIGHT * 26.0
	await _lay_block(place)
	await _back("the second boss, through the floor", place, place + Vector3.DOWN * 25.0, Vector3.RIGHT)
	_drop_block()
	boss.jump_to_phase(4)
	for i in 3 * Engine.physics_ticks_per_second:
		_game.player.reset_to(Vector3(mid.x, boss.floor_y() + 13.0, mid.z) + Vector3.LEFT * 20.0)
		await physics_frame
	for turn: float in [0.05, 0.2, 0.4, 0.6, 0.8]:
		var out: Vector3 = boss.floors.ramp_line.rotated(Vector3.UP, turn)
		await _back("the second boss, at the foot of its climb, %.2f round" % turn, Vector3.INF,
			Vector3(mid.x, boss.floor_y() - 3.0, mid.z) + out * 52.0, out)
	boss.exit_arena()


func _mind() -> void:
	Harness.enter_world(_game, 3)
	await physics_frame
	var boss = Harness.module(_game, 3)
	var mid: Vector3 = boss.pad.global_position
	var out := Vector3.RIGHT.rotated(Vector3.UP, 0.5)
	var place: Vector3 = mid + out * 26.0 + Vector3.UP * 3.0
	await _lay_block(place)
	await _back("the third boss, over the rim", place, mid + out * 58.0 + Vector3.UP * 6.0, out)
	await _back("the third boss, through the floor", place, mid + out * 26.0 + Vector3.DOWN * 25.0, out)
	_drop_block()
	# The hand falls where the ball would come down. It is not solid before the ball is off it.
	boss.hand.heading = out
	boss.hand.pose = ClockHand.Pose.FALLING
	_game.player.reset_to(mid + out * 58.0 + Vector3.UP * 6.0, Vector3.ZERO)
	var at := await _returned(mid + out * 58.0)
	_t.check("the third boss, with the hand on its way down there: beside it", at.is_finite() and not boss.hand.over(at, 2.0), str(at - mid))
	boss.exit_arena()


func _great() -> void:
	_game.flow.enter_stage(8, Vector3.ZERO, false)
	await physics_frame
	_game.flow.enter_boss(Vector3(0.0, 0.0, 20.0))
	await physics_frame
	var boss = _game.ctx.boss
	for phase: int in [1, 4]:
		if phase == 4:
			boss.fight.begin(3)
		await physics_frame
		var start: Array = boss.fight.start(phase - 1, true)
		await _lay_block(start[0])
		await _back("the last boss, phase %d" % phase, start[0], start[0] + Vector3.DOWN * 100.0, -start[1])
		_drop_block()


# Throws the ball to `from`, outwards, and follows it until ROLL_S after the game has set it back.
func _back(label: String, taken: Vector3, from: Vector3, out: Vector3) -> void:
	_game.player.reset_to(from, out * SPEED)
	var at := await _returned(from)
	if not _t.check("%s: it is set back" % label, at.is_finite(), str(at)):
		return
	var speed: float = _game.player.planar_velocity().length()
	if taken.is_finite():
		var gap := Vector2(at.x - taken.x, at.z - taken.z).length() - BLOCK_R
		_t.check("%s: beside the block" % label, gap >= 1.0, "%.2f m between them" % gap)
	_t.check("%s: as fast as before" % label, absf(speed - SPEED) < 1.5, "%.2f m/s" % speed)
	var far := 0.0
	for i in roundi(ROLL_S * Engine.physics_ticks_per_second):
		await physics_frame
		var now: Vector3 = _game.player.ball_position()
		far = maxf(far, Vector2(now.x - at.x, now.z - at.z).length())
	_t.check("%s: and it rolls away" % label, far >= ROLLS_M, "%.1f m" % far)


# Where the ball is right after it was set back, or INF.
func _returned(from: Vector3) -> Vector3:
	var before := from
	for i in roundi(BACK_S * Engine.physics_ticks_per_second):
		await physics_frame
		var now: Vector3 = _game.player.ball_position()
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
