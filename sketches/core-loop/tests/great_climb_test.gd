extends SceneTree

# PLANT --plant-always-loose -> [a push before the second knock grinds it on a little and is no turn]

const T := preload("res://tests/support/t.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")
const BallGlow := preload("res://src/movement/ball_glow.gd")

# The heavy ball on its climb (world/great_climb.gd), at 60, 90 and 120 physics ticks a second: a push in the second
# after the short knock is one turn, a glowing one is three and spends the glow, any other push still moves it a little,
# it leaves faster than its pusher, it never rolls back, it waits on and on, and it ends at the top.

const ROWS := [[0, 0, 0, 10], [0, 60, 400, 10]]
const RUN := 14.0


class Hand:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var pull := Vector3.ZERO
	var kit := {"hooked": false, "anchor_body": null}
	var let_go := 0

	func release_grapple() -> void:
		kit.hooked = false
		let_go += 1

	func add_external_accel(more: Vector3) -> void:
		pull += more

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	var t := T.new("great_climb_test")
	await process_frame
	for rate: int in [60, 90, 120]:
		var tick: float = 1.0 / rate
		var hand := Hand.new()
		var climb := GreatClimb.new()
		root.add_child(climb)
		climb.set_physics_process(false)
		climb.setup(hand, ROWS, 5, func(_x: float, z: float) -> float: return z * 0.15)
		var carries: Array[float] = []
		climb.pushed.connect(func(_left: int, _strength: float, _steamed: bool, carry: float) -> void: carries.append(carry))
		hand.at = Vector3(0, 0, -500)
		var start: float = climb.gone
		for i in 20 * rate:
			climb.step(tick)
		t.check("%d Hz: left alone it waits where it is" % rate, climb.gone == start and climb.turns_left == 5)
		climb.reset(5)
		hand.state.velocity = Vector3(0, 0, RUN)
		_lean(hand, climb)
		if T.plant_active("--plant-always-loose"):
			climb.clock = 0.6
		for i in floori(0.4 * rate):
			_lean(hand, climb)
			climb.step(tick)
		var ground: float = climb.gone - start
		t.check("%d Hz: a push before the second knock grinds it on a little and is no turn" % rate,
			climb.state == GreatClimb.STUCK and climb.turns_left == 5 and ground > 0.2 and ground < 3.0, "%.2f m" % ground)
		var spent := 0.4
		var back := false
		var last: float = climb.gone
		var worst_gap := 0.0
		while climb.state != GreatClimb.HOME and spent < 120.0:
			_lean(hand, climb)
			climb.step(tick)
			back = back or climb.gone < last
			last = climb.gone
			spent += tick
			worst_gap = maxf(worst_gap, absf((climb.mate - climb.centre()).dot(climb.way()) - (hand.at - climb.centre()).dot(climb.way())))
		t.check("%d Hz: five pushes bring it to the top in under a minute" % rate, carries.size() == 5 and spent < 60.0, "%d, %.2f s" % [carries.size(), spent])
		t.check("%d Hz: it leaves faster than its pusher" % rate, carries.min() > RUN)
		t.check("%d Hz: it never rolls back" % rate, not back)
		t.check("%d Hz: it ends at the end of the way" % rate, climb.centre().distance_to(Vector3(0, 60 + GreatClimb.RADIUS - 1.0, 400)) < 0.2, str(climb.centre()))
		t.check("%d Hz: the ball beside keeps level" % rate, worst_gap < 4.0, "%.2f m" % worst_gap)
		var rests := [0]
		climb.rested.connect(func() -> void: rests[0] += 1)
		var rocked := [0.0, 0.0]
		var moved: float = climb.gone
		for i in 6 * rate:
			climb.step(tick)
			rocked = [minf(rocked[0], climb.tipped()), maxf(rocked[1], climb.tipped())]
			if i == 2 * rate:
				t.check("%d Hz: at the top it is not still at once" % rate, rests[0] == 0)
		t.check("%d Hz: it rocks once back and once on, less, then lies still and says so once" % rate,
			rests[0] == 1 and rocked[0] < -0.05 and rocked[1] > 0.02 and rocked[1] < -rocked[0] and climb.tipped() == 0.0 and climb.gone == moved, "%s, %d" % [rocked, rests[0]])
		climb.glow = BallGlow.new()
		climb.glow.value = 1.0
		climb.reset(5)
		for i in 2 * rate:
			_lean(hand, climb)
			climb.step(tick)
		t.check("%d Hz: a glowing push is three turns and spends the glow" % rate, climb.turns_left == 2 and climb.glow.value == 0.0, "%d left" % climb.turns_left)
		hand.at = climb.centre() - climb.way() * 20.0
		hand.pull = Vector3.ZERO
		climb.step(tick)
		t.check("%d Hz: rolling, it takes the ball behind it along" % rate, climb.state == GreatClimb.ROLLING and hand.pull.dot(climb.way()) > 1.0, str(hand.pull))
		climb.reset(5)
		hand.at = climb.centre() - climb.way() * 20.0
		hand.pull = Vector3.ZERO
		climb.step(tick)
		t.check("%d Hz: lying still, it does not" % rate, hand.pull == Vector3.ZERO)
		climb.free()
	quit(t.verdict())


func _lean(hand: Hand, climb: GreatClimb) -> void:
	hand.at = climb.centre() - climb.way() * (GreatClimb.RADIUS + 1.2)
