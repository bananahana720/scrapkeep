extends "res://tests/support/safe_return_case.gd"
# guards: src/boss/safe_return.gd place way
# guards: src/presentation/great_boss.gd rescue_point rescue_velocity may_set_down

# smoke: fixed-fps=90

# The last boss, in its bowl and on its climb.

const GreatBoss := preload("res://src/presentation/great_boss.gd")


func _suite() -> String:
	return "safe_return_great_test"


func _table() -> String:
	return "beyond"


func _cases() -> void:
	await _great()


func _great() -> void:
	_flow.enter_stage(8, Vector3.ZERO, false)
	await physics_frame
	_flow.enter_boss(Vector3(0.0, 0.0, 20.0))
	await physics_frame
	var boss: GreatBoss = _game.ctx.boss
	for phase: int in [1, 4]:
		if phase == 4:
			boss.fight.begin(3)
		await physics_frame
		var _in := _t.check("the last boss is in phase %d" % phase, boss.active() and boss.phase == phase, str(boss.phase))
		var start := boss.fight.start(phase - 1, true)
		var place: Vector3 = start[0]
		var way: Vector3 = start[1]
		await _lay_block(place)
		await _back("the last boss, phase %d" % phase, place, place + Vector3.DOWN * 100.0, -way)
		_drop_block()
