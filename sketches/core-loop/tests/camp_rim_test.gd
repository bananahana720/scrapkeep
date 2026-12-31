# smoke: solo
extends "res://tests/camp_way_out_test.gd"
# slow: rolls up the rock round Camp, at three rates
# guards: src/world/camp_ground.gd _make_rim_solid _read _add_solid
# old map: Camp is the same in front of every map, and no run is played here

# The part of camp_way_out_test.gd that drives at the rock. Its rules stand there.


func _initialize() -> void:
	_t = T.new("camp_rim_test")
	super()


func _parts() -> void:
	for row: Array in UP_THE_ROCK:
		await _up_the_rock(row)
	await _fresh()
	await _rock()
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _on_the_rock(rate)
	Engine.physics_ticks_per_second = usual
