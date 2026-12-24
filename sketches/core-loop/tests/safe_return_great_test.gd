extends "res://tests/support/safe_return_case.gd"

# smoke: fixed-fps=90

# The last boss, in its bowl and on its climb.


func _suite() -> String:
	return "safe_return_great_test"


func _table() -> String:
	return "beyond"


func _cases() -> void:
	await _great()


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
		_t.check("the last boss is in phase %d" % phase, boss.active() and boss.phase == phase, str(boss.phase))
		var start: Array = boss.fight.start(phase - 1, true)
		await _lay_block(start[0])
		await _back("the last boss, phase %d" % phase, start[0], start[0] + Vector3.DOWN * 100.0, -start[1])
		_drop_block()
