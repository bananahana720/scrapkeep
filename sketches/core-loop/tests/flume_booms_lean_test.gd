extends SceneTree

# A horn that leant out for a throw swings back over its own foot, also when the ball goes for another horn meanwhile.
# guards: src/combat/flume_booms.gd settle, src/combat/flume_booms.gd horn_yaw
const Booms := preload("res://src/combat/flume_booms.gd")
const T := preload("res://tests/support/t.gd")
const STEP := 1.0 / 90.0
const HEIGHT_HIGH := 6.0


func _initialize() -> void:
	var t := T.new("flume_booms_lean_test")
	for other: int in [1, 2]:
		var booms := Booms.new()
		booms.lean = 0.7
		booms.lift = HEIGHT_HIGH
		var most := 0.0
		var places: Array[Vector3] = []
		for i in Booms.COUNT:
			places.append(booms.horn_point(i))
		for tick in 120:
			if tick == 5:
				booms.live = other
			booms.settle(STEP)
			for i in Booms.COUNT:
				most = maxf(most, booms.horn_point(i).distance_to(places[i]) / STEP)
				places[i] = booms.horn_point(i)
		var swings := Booms.LEAN_BACK * Booms.REACH + Booms.LIFT_BACK
		var _ok := t.check("horn %d takes over: none jumps" % other, most <= swings, "%.0f m/s at most, a boom swings %.0f" % [most, swings])
		_ok = t.check("horn %d takes over: the first is back over its foot" % other, is_zero_approx(booms.horn_yaw(0)) and is_zero_approx(booms.lifted(0)), "%.2f rad" % booms.horn_yaw(0))
	quit(t.verdict())
