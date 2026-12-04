extends "res://tests/boss_lead_line_brindle_test.gd"
# smoke: timeout=300s


func _run() -> void:
	_game.ctx.calm = true
	var fight := await _brindle()
	var boss = fight["boss"]
	var centre: Vector3 = fight["centre"]
	_brindle_scenarios(boss, centre, fight["nose"])
	_bank_stun_check(boss, centre)
	_rest_at_bank_check(boss, centre)
	boss.set_physics_process(true)
	_finish("boss_lead_line_brindle_ram_test", 8)
