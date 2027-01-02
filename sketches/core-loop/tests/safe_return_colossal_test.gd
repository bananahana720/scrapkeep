extends "res://tests/support/safe_return_case.gd"
# smoke: fixed-fps=90
# slow: two whole boss fights are set up, and the ball falls out of them nine times
# guards: src/boss/safe_return.gd place way
# guards: src/boss/colossal_boss.gd hold_ball_in rescue_point safe_place rescue_velocity
# guards: src/boss/waking.gd rescue_point may_set_down
# guards: src/boss/mind.gd may_set_down

# The second and the third boss. The ramp of the climb needs no block, its closed foot is one.

const Waking := preload("res://src/boss/waking.gd")
const Mind := preload("res://src/boss/mind.gd")
const ClockHand := preload("res://src/boss/mind_clock_hand.gd")


func _suite() -> String:
	return "safe_return_colossal_test"


func _cases() -> void:
	await _waking()
	await _mind()


func _waking() -> void:
	Harness.enter_world(_game, 2)
	await physics_frame
	var boss: Waking = Harness.module(_game, 2)
	var mid := boss.pad.global_position
	var place: Vector3 = Vector3(mid.x, boss.floor_y() + 12.0, mid.z) + Vector3.RIGHT * 26.0
	await _lay_block(place)
	await _back("the second boss, through the floor", place, place + Vector3.DOWN * 25.0, Vector3.RIGHT)
	_drop_block()
	boss.jump_to_phase(4)
	for i in 3 * Engine.physics_ticks_per_second:
		_ball.reset_to(Vector3(mid.x, boss.floor_y() + 13.0, mid.z) + Vector3.LEFT * 20.0)
		await physics_frame
	for turn: float in [0.05, 0.2, 0.4, 0.6, 0.8]:
		var out := boss.floors.ramp_line.rotated(Vector3.UP, turn)
		await _back("the second boss, at the foot of its climb, %.2f round" % turn, Vector3.INF,
			Vector3(mid.x, boss.floor_y() - 3.0, mid.z) + out * 52.0, out)
	boss.exit_arena()


func _mind() -> void:
	Harness.enter_world(_game, 3)
	await physics_frame
	var boss: Mind = Harness.module(_game, 3)
	var mid := boss.pad.global_position
	var out := Vector3.RIGHT.rotated(Vector3.UP, 0.5)
	var place: Vector3 = mid + out * 26.0 + Vector3.UP * 3.0
	await _lay_block(place)
	await _back("the third boss, over the rim", place, mid + out * 58.0 + Vector3.UP * 6.0, out)
	await _back("the third boss, through the floor", place, mid + out * 26.0 + Vector3.DOWN * 25.0, out)
	_drop_block()
	# The hand falls where the ball would come down. It is not solid before the ball is off it.
	boss.hand.heading = out
	boss.hand.pose = ClockHand.Pose.FALLING
	_ball.reset_to(mid + out * 58.0 + Vector3.UP * 6.0, Vector3.ZERO)
	var at := await _returned(mid + out * 58.0)
	var _beside := _t.check("the third boss, with the hand on its way down there: beside it", at.is_finite() and not boss.hand.over(at, 2.0), str(at - mid))
	boss.exit_arena()
