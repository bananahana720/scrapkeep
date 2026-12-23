extends SceneTree

# PLANT --plant-dark -> [white it is the brightest thing that moves]

const BallLamp := preload("res://src/presentation/ball_lamp.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("ball_lamp_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fire := Color(1.0, 0.5, 0.2)
	var lamp := BallLamp.new(1.0, 0.5 if T.plant_active("--plant-dark") else 8.0)
	var moving := Node3D.new()
	root.add_child(moving)
	moving.position = Vector3(50, 0, 0)
	moving.add_child(lamp)
	lamp.show_at(Vector3(3, 4, 5), 0.0, fire)
	t.check("cold it keeps its small own light", is_equal_approx(lamp.light_energy, 1.0) and lamp.light_color == BallLamp.COLD_COLOR and lamp.visible)
	t.check("it stands over the ball, whatever it hangs under", lamp.global_position.is_equal_approx(Vector3(3, 4.0 + BallLamp.UP_M, 5)), str(lamp.global_position))
	var last := 0.0
	var rises := true
	for i in 21:
		lamp.show_at(Vector3.ZERO, i / 20.0, fire)
		rises = rises and lamp.light_energy >= last
		last = lamp.light_energy
	t.check("it only gets brighter as the ball gets hotter", rises)
	t.check("white it is the brightest thing that moves", is_equal_approx(last, 8.0) and lamp.light_color.is_equal_approx(fire), "%.2f" % last)
	FlashGuard.on = true
	lamp.show_at(Vector3.ZERO, 1.0, fire)
	t.check("with fewer flashes it stays calmer", lamp.light_energy < 8.0 * 0.5 and lamp.light_energy > 1.0, "%.2f" % lamp.light_energy)
	FlashGuard.reset_for_tests()
	var dark := BallLamp.new(0.0, 8.0)
	root.add_child(dark)
	dark.show_at(Vector3.ZERO, 0.0, fire)
	t.check("a ball with no cold light costs none", not dark.visible)
	dark.free()
	moving.free()
	quit(t.verdict())
