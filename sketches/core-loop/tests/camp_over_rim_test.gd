# smoke: solo
extends "res://tests/camp_way_out_test.gd"
# slow: rolls home from beyond the rim at three rates, up to 20 s a roll
# guards: src/world/camp_ground.gd _make_rim_solid _read _add_solid
# old map: Camp is the same in front of every map, and no run is played here

# The part of camp_way_out_test.gd that sets the ball down beyond the rim. Its rules stand there.


func _initialize() -> void:
	_t = T.new("camp_over_rim_test")
	super()


func _parts() -> void:
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _over_the_rim(rate)
	Engine.physics_ticks_per_second = usual
