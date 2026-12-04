# smoke: solo (three boots of the Waking arena, two on dial 1; 25 s on a 4-core cloud box on 2026-10-23 with the other half running beside it)
extends "res://tests/boss_weak_crew_test.gd"


func _run() -> void:
	_t = T.new("boss_weak_crew_record_test")
	await _record_survives()
	await _stats()
	_finish()
