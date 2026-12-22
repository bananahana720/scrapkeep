extends SceneTree

# PLANT --plant-always-loose -> [a push before the second knock does nothing]

const T := preload("res://tests/support/t.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")

# The heavy ball on its climb (world/great_climb.gd), at 60, 90 and 120 physics ticks a second: it can be pushed only in
# the second after the short knock, one push is one turn, it never rolls back, it waits on and on, and it ends at the top.

const ROWS := [[0, 0, 0, 10], [0, 60, 400, 10]]


class Hand:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	var t := T.new("great_climb_test")
	for rate: int in [60, 90, 120]:
		var tick: float = 1.0 / rate
		var hand := Hand.new()
		var climb := GreatClimb.new()
		root.add_child(climb)
		climb.set_physics_process(false)
		climb.setup(hand, ROWS, 5, func(_x: float, z: float) -> float: return z * 0.15)
		hand.at = Vector3(0, 0, -500)
		var start: float = climb.gone
		for i in 20 * rate:
			climb.step(tick)
		t.check("%d Hz: left alone it waits where it is" % rate, climb.gone == start and climb.turns_left == 5)
		climb.reset(5)
		hand.state.velocity = Vector3(0, 0, 14)
		hand.at = climb.centre() - climb.way() * (GreatClimb.RADIUS + 1.2)
		if T.plant_active("--plant-always-loose"):
			climb.clock = 0.6
		for i in floori(0.4 * rate):
			climb.step(tick)
		t.check("%d Hz: a push before the second knock does nothing" % rate, climb.state == GreatClimb.STUCK and climb.turns_left == 5)
		var spent := 0.4
		var back := false
		var last: float = climb.gone
		var worst_gap := 0.0
		while climb.state != GreatClimb.HOME and spent < 120.0:
			hand.at = climb.centre() - climb.way() * (GreatClimb.RADIUS + 1.2)
			climb.step(tick)
			back = back or climb.gone < last
			last = climb.gone
			spent += tick
			worst_gap = maxf(worst_gap, absf((climb.mate - climb.centre()).dot(climb.way()) - (hand.at - climb.centre()).dot(climb.way())))
		t.check("%d Hz: five pushes bring it to the top in under a minute" % rate, climb.turns_left == 0 and spent < 60.0, "%.2f s" % spent)
		t.check("%d Hz: it never rolls back" % rate, not back)
		t.check("%d Hz: it ends at the end of the way" % rate, climb.centre().distance_to(Vector3(0, 60 + GreatClimb.RADIUS - 1.0, 400)) < 0.2, str(climb.centre()))
		t.check("%d Hz: the ball beside keeps level" % rate, worst_gap < 4.0, "%.2f m" % worst_gap)
		climb.free()
	quit(t.verdict())
