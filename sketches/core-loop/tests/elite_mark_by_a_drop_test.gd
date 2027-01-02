extends SceneTree
# Where the mark of an elite's trick is laid by a drop or on a bank, asked of `laid` alone, with made-up answers for the ground. The
# mark must leave the way out that has ground to stop on: the arrow over the ball looks for that ground, and would lead
# across a mark that leaves another way. And no ball that starts from its brakes climbs out in time, so a level way wins.

# guards: src/combat/elite_affixes.gd laid
# PLANT --plant-no-room -> [a standing ball: a way with no drop in reach wins over an earlier one]
# PLANT --plant-first-way -> [a standing ball: with a drop in reach of every way, the most room wins]
# PLANT --plant-cut-off -> [a standing ball: a mark with its middle over a drop loses to one on the ball's ground]
# PLANT --plant-long-way -> [a ball that rolls at a drop: it is out before its pilot has seen the mark]
# PLANT --plant-climb -> [a standing ball on a bank: a level way wins over a climb]
# PLANT --plant-climb-last -> [a standing ball on a bank: a climb wins over a drop]
# PLANT --plant-into-body -> [a standing ball close to the machine: a climb wins over a level way into its body]
# PLANT --plant-fence-side -> [a fence begins on the side the ball can roll to]

const Affixes := preload("res://src/combat/elite_affixes.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const T := preload("res://tests/support/t.gd")

const SOURCE := "res://src/combat/elite_affixes.gd"
const MACHINE := Vector3.ZERO
const BALL := Vector3(10.0, 0.0, 0.0)
# An armoured machine stands so near.
const CLOSE := Vector3(5.2, 0.0, 0.0)
# The way back from the machine, and two that a ring tries after it.
const BACK := Vector3.RIGHT
const FIRST_SIDE := Vector3.BACK
const SECOND_SIDE := Vector3.FORWARD
const DRAWN_M := 4.0
const LEAN := 0.5
# Ground that rises by this much for each metre away from the machine.
const BANK := 0.3
const ROLL_MPS := 3.0
const FENCE := {"lean": LEAN, "length": 12.0}
const FENCE_M := 1.3

var _t := T.new("elite_mark_by_a_drop_test")


func _initialize() -> void:
	PlantLines.lay({
		"--plant-no-room": [SOURCE, "if room.is_valid() else INF", "if false else INF"],
		"--plant-first-way": [SOURCE, "if metres > most:", "if most == -INF:"],
		"--plant-cut-off": [SOURCE, "metres = minf(metres, 0.0)", "pass"],
		"--plant-long-way": [SOURCE, "to_go = minf(to_go, ahead.length() * SEEN_S)", "pass"],
		"--plant-climb": [SOURCE, "if climbs > CLIMB:", "if false:"],
		"--plant-climb-last": [SOURCE, "metres = minf(metres, -climbs)", "continue"],
		"--plant-into-body": [SOURCE, "metres = minf(metres, -1.0)", "pass"],
		"--plant-fence-side": [SOURCE, "if half != Vector3.ZERO and rolls.is_valid() and not rolls.call(at, at - half):", "if false:"],
	})

	var out := _way_left({BACK: 2.0, FIRST_SIDE: 3.0, SECOND_SIDE: INF})
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball: a way with no drop in reach wins over an earlier one", out.is_equal_approx(SECOND_SIDE), str(out))
	out = _way_left({BACK: 1.0, FIRST_SIDE: 5.0, SECOND_SIDE: 3.0})
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball: with a drop in reach of every way, the most room wins", out.is_equal_approx(FIRST_SIDE), str(out))

	# The drop lies towards the machine, where a mark that leaves the way back has its middle.
	out = _way_left({BACK: INF, FIRST_SIDE: 3.0}, Callable(), MACHINE, func(_from: Vector3, to: Vector3) -> bool: return to.x > BALL.x - 1.0)
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball: a mark with its middle over a drop loses to one on the ball's ground", out.is_equal_approx(FIRST_SIDE), str(out))

	var bank := func(place: Vector3) -> float: return place.x * BANK
	out = _way_left({BACK: INF, FIRST_SIDE: 3.0}, bank)
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball on a bank: a level way wins over a climb", out.is_equal_approx(FIRST_SIDE), str(out))
	out = _way_left({BACK: INF}, bank)
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball on a bank: a climb wins over a drop", out.is_equal_approx(BACK), str(out))

	# The ground rises gently every way but towards the machine, and no drop is near.
	out = _way_left({BACK: INF, FIRST_SIDE: INF, SECOND_SIDE: INF, -BACK: INF, (BACK + FIRST_SIDE).normalized(): INF,
		(BACK + SECOND_SIDE).normalized(): INF, (FIRST_SIDE - BACK).normalized(): INF, (SECOND_SIDE - BACK).normalized(): INF},
		func(place: Vector3) -> float: return maxf(0.0, place.distance_to(BALL) * 0.1) if place.x > BALL.x - 1.0 else 0.0, CLOSE)
	@warning_ignore("return_value_discarded")
	_t.check("a standing ball close to the machine: a climb wins over a level way into its body", out.x > -0.1, str(out))

	var mark := Affixes.laid({"lean": LEAN}, MACHINE, BALL, DRAWN_M, _anywhere, BACK * ROLL_MPS,
		func(_mark: Dictionary, _out: Vector3) -> float: return -1.0)
	var at: Vector3 = mark["at"]
	var exit_m := DRAWN_M - BALL.distance_to(at)
	@warning_ignore("return_value_discarded")
	_t.check("a ball that rolls at a drop: it is out before its pilot has seen the mark",
		exit_m > 0.0 and exit_m <= ROLL_MPS * Affixes.SEEN_S + 0.001, "%.2f m to the edge" % exit_m)

	# The ground ends to one side of the ball, then to the other.
	for side: float in [-1.0, 1.0]:
		var rolls := func(_from: Vector3, to: Vector3) -> bool: return to.z * side > -1.0
		var fence := Affixes.laid(FENCE, MACHINE, BALL, FENCE_M, rolls)
		var begins: Vector3 = fence["at"]
		var along: Vector3 = fence["along"]
		var ends := begins + along * float(FENCE["length"])
		@warning_ignore("return_value_discarded")
		_t.check("a fence begins on the side the ball can roll to",
			rolls.call(BALL, begins) and is_equal_approx(begins.z, -ends.z), "from %s to %s" % [begins, ends])
	quit(_t.verdict())


func _anywhere(_from: Vector3, _to: Vector3) -> bool:
	return true


# The way out that the ring leaves a standing ball, when `rooms` tells the ground behind some ways and the rest have less.
func _way_left(rooms: Dictionary, ground := Callable(), machine := MACHINE, rolls: Callable = _anywhere) -> Vector3:
	var mark := Affixes.laid({"lean": LEAN}, machine, BALL, DRAWN_M, rolls, Vector3.ZERO,
		func(_mark: Dictionary, out: Vector3) -> float:
			for way: Vector3 in rooms:
				if out.is_equal_approx(way):
					return rooms[way]
			return -2.0, ground)
	var at: Vector3 = mark["at"]
	return (BALL - at).normalized()
