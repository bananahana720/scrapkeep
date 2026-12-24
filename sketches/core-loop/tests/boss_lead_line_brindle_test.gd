extends "res://tests/boss_lead_line_test.gd"
# smoke: timeout=300s

# Brindle's attacks in boss_lead_line_test's cases, whose header states them: his charge, his hook turn's cued
# charge and the balls that ride the Slag Bowl's bank.
#
# PLANT --plant-aim-at-ball -> [a ball riding the bank at top speed is met by Brindle's charge]
# PLANT --plant-long-lane -> [a lane at a ball at top speed ends inside the bowl]


func _run() -> void:
	_game.ctx.calm = true
	await _brindle()
	_finish("boss_lead_line_brindle_test")
