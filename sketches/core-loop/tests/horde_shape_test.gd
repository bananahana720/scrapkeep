extends SceneTree

# The shape of a horde as the director sends it, with every living machine told to it as the world does. It rises by one
# pack at its sign and a second when few of the first are left near the ball. Then nobody new comes until hardly anybody
# is left, the ball has rolled on, or the park's table drops. Then two packs at once, marked as long as a horde's sign,
# and after them it refills. Metres and machines decide, never a clock, and never more than HORDE_ROOM are there at once.
# While it lets up it asks for room for both packs of the peak, so that the world sends far machines away in time.
# In the parks a whole pack finds a place from poses that got a short one or nobody: before a wall and near a rim.
# A horde that begins with the few of a camp brings a whole pack at the same sign.
# Those of a pack who stay 60 to 90 m away hold up neither the peak nor the rest, once nobody has been within 50 m for 3 s.
# Not covered: that park_table.gd calls horde_drops() at its peak, and that world.gd counts packs_near anew each step.
# PLANT --plant-first -> [a horde begins with one pack]: all its packs come with the sign, as before
# PLANT --plant-steady -> [with 4 alive near a ball that stands still nobody comes to the end of the horde]: a pack whenever there is room, as before
# PLANT --plant-rise-soon -> [with 5 of it left near the ball no second comes]: the second comes too soon
# PLANT --plant-rise-late -> [with 4 left the second comes, one pack]: it comes too late
# PLANT --plant-clock -> [with 4 alive near a ball that stands still nobody comes to the end of the horde]: time alone ends the let-up
# PLANT --plant-few -> [with 3 left within 100 m the peak comes]: one fewer is asked for
# PLANT --plant-far -> [with 3 left within 100 m the peak comes]: machines out of reach hold the peak up
# PLANT --plant-no-roll -> [and the peak then]: a ball that rolls on waits longer
# PLANT --plant-roll-sum -> [a ball that takes 4 along meets nobody new before 150 m since the last pack]: metres before the last pack count too
# PLANT --plant-no-drop -> [the table's peak brings the peak of the horde, with 4 alive]: the table is not heard
# PLANT --plant-one -> [the peak is two whole packs at once, marked 3 s ahead, with 0 left]: the peak is one pack
# PLANT --plant-greedy -> [which is two whole packs, with 4 alive]: the first pack takes the places of the second
# PLANT --plant-marks -> [the peak is two whole packs at once, marked 3 s ahead, with 0 left]: its marks stand for a second
# PLANT --plant-no-refill -> [after it one pack at a time comes as soon as it has room, with 0 left before]: nobody comes after the peak
# PLANT --plant-room -> [never more than 14 alive and on the way at once]: those far off are not counted
# PLANT --plant-gap -> [never more than 14 alive and on the way at once]: a pack is sent on the count of the step before, while others land
# PLANT --plant-spot -> [park_dam: a whole pack from every pose]: the first place where one can stand is taken, as before
# PLANT --plant-ahead -> [park_dam: a whole pack from every pose]: only the way ahead is looked at
# PLANT --plant-room-late -> [with 4 near and 4 left far behind, who go when asked, the peak is two whole packs]: room for one pack is asked for, as before
# PLANT --plant-crew-alone -> [a horde that begins with a camp's few brings a whole pack with them]: the few come alone, as before
# PLANT --plant-bare-never -> [with 4 left who stay 60 to 90 m away the peak comes, within a second after 3 s]: they hold it up, as before
# PLANT --plant-bare-soon -> [and not before nobody was within 50 m for 3 s]: it comes after one
# PLANT --plant-bare-close -> [with one of the 4 at 49 m nobody comes]: only those within 40 m are targets
# PLANT --plant-bare-rest -> [a horde that has sent everybody rests within 8 s when its last 4 stay 60 to 90 m away]: they keep it on, as before
# PLANT --plant-bare-way -> [and not before nobody was within 50 m for 3 s]: the time a pack is on its way counts too
# PLANT --plant-bare-far -> [and it lands where the ball has a target at once, the first of each pack 36 to 46 m away]: as far off as any other
# PLANT --plant-bare-now -> [before a ball at 30 m/s too both packs land whole, 30 to 66 m from it]: no lead for the ball's way
# PLANT --plant-camp-gaps -> [with any two camps of a park broken a horde still begins with a whole pack]: the broken ones keep their places
# guards: src/world/horde_shape.gd wanted
# guards: src/world/director.gd _horde_pack
# guards: src/world/director.gd _bare
# guards: src/world/horde_shape.gd room_for
# guards: src/world/horde_shape.gd waits_for_first
# guards: src/world/director.gd horde_wants_room
# guards: src/world/director.gd _step_rhythm
# guards: src/world/horde_shape.gd sent
# guards: src/world/horde_shape.gd rolls
# guards: src/world/director.gd _send_wave
# guards: src/world/director.gd _stand_groups
# guards: src/world/director.gd _horde_spot
# guards: src/world/director.gd _standing
# guards: src/world/director.gd horde_drops
# guards: src/world/director.gd tell_pack

const T := preload("res://tests/support/t.gd")
const Director := preload("res://src/world/director.gd")
const Rhythm := preload("res://src/world/crowd_rhythm.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const STEP := 1.0 / 60.0
const SEEDS := 4
const AHEAD := Vector2(0.0, 1.0)
# The words of the design, not the constants of the code.
const RISE_LEFT := 4
const FEW := 3
const ROLLS_ON_M := 150.0
const NEAR_M := 100.0
# One of a pack within so many metres is a target. So long there must have been none.
const CLOSE_M := 50.0
const BARE_S := 3.0
# Then a pack lands this near: 36 to 44 m ahead, and up to 9 m to the side.
const BARE_FROM_M := 36.0
const BARE_TO_M := 46.0
# Measured as they land: a pack is up to 22 m deep, and one comes a moment after the other.
const LANDS_FROM_M := 30.0
const LANDS_TO_M := 66.0
# A horde left behind ends 4 s later.
const REST_SOON_S := 8.0
const FAR_OFF: Array[float] = [60.0, 70.0, 80.0, 90.0]
# As world.gd sets it.
const LAND_EVERY := 2
# As often the world looks whether the horde wants room, and sends those left far behind away.
const LOOK_EVERY := 12
const DRIVE_MS := 40.0
const ROLL_MS := 20.0
const SOON_S := 2.0
const WHOLE_S := 60.0
# The ball stands so far from a camp whose crew comes, in a park where camps have long begun to send them.
const CAMP_M := 60.0
const CAMPS_OPEN_S := 600.0
const PLANTS := {
	"--plant-first": ["res://src/world/director.gd", "groups if _limited else 1", "groups"],
	"--plant-steady": ["res://src/world/horde_shape.gd", "if part != Part.PEAK:", "if false:"],
	"--plant-rise-soon": ["res://src/world/horde_shape.gd", "near <= RISE_LEFT", "near <= RISE_LEFT + 1"],
	"--plant-rise-late": ["res://src/world/horde_shape.gd", "near <= RISE_LEFT", "near < RISE_LEFT"],
	"--plant-clock": ["res://src/world/horde_shape.gd", "_rolled += metres", "_rolled += metres + 0.1"],
	"--plant-few": ["res://src/world/horde_shape.gd", "near > FEW", "near >= FEW"],
	"--plant-far": ["res://src/world/director.gd", "\tif spot.distance_to(ball) <= PACK_NEAR_M:", "\tif true:"],
	"--plant-no-roll": ["res://src/world/horde_shape.gd", "ROLLS_ON_M := 150.0", "ROLLS_ON_M := 200.0"],
	"--plant-roll-sum": ["res://src/world/horde_shape.gd", "\t_rolled = 0.0\n", ""],
	"--plant-no-drop": ["res://src/world/director.gd", "\t\t_shape.drop()", "\t\tpass"],
	"--plant-one": ["res://src/world/horde_shape.gd", "PEAK_PACKS := 2", "PEAK_PACKS := 1"],
	"--plant-greedy": ["res://src/world/director.gd", "(groups - stood - 1) * HORDE_PACK.x", "0"],
	"--plant-marks": ["res://src/world/director.gd", "\t_arrival_s = CrowdRhythm.SIGN_S", "\t_arrival_s = ARRIVAL"],
	"--plant-no-refill": ["res://src/world/horde_shape.gd", "if _owed > 0 else 1", "if _owed > 0 else 0"],
	"--plant-room": ["res://src/world/director.gd", "mini(most - alive, _room_in_all())", "(most - alive)"],
	"--plant-gap": ["res://src/world/director.gd", "if _wave_left > 0.0 or yard_full():", "if yard_full():"],
	"--plant-spot": ["res://src/world/director.gd", "if stand == many:", "if true:"],
	"--plant-ahead": ["res://src/world/director.gd", "for i in TRIES * 12:", "for i in TRIES * 6:"],
	"--plant-room-late": ["res://src/world/director.gd", "else _shape.room_for()", "else 1"],
	"--plant-crew-alone": ["res://src/world/director.gd", "\twhile stood > 0 and", "\twhile false and"],
	"--plant-bare-never": ["res://src/world/director.gd", "_shape.wanted(0 if _bare() else packs_near,", "_shape.wanted(packs_near,"],
	"--plant-bare-soon": ["res://src/world/director.gd", "BARE_S := 3.0", "BARE_S := 1.0"],
	"--plant-bare-close": ["res://src/world/director.gd", "FIGHT_M := 50.0", "FIGHT_M := 40.0"],
	"--plant-bare-rest": ["res://src/world/director.gd", "(pack_near and not left)", "pack_near"],
	"--plant-bare-far": ["res://src/world/director.gd", "var far := BARE_AHEAD if _bare() else HORDE_AHEAD", "var far := HORDE_AHEAD"],
	"--plant-bare-now": ["res://src/world/director.gd", "ball + velocity * ARRIVAL if _bare() else ball", "ball"],
	"--plant-camp-gaps": ["res://src/world/director.gd", "func _may_come(kind: String) -> bool:\n", "func _may_come(kind: String) -> bool:\n	if true:\n		return true\n"],
	"--plant-bare-way": ["res://src/world/director.gd", "if _pack_fights or not arrivals.is_empty() else", "if _pack_fights else"],
}
# Where a ball stood, the way it faced in degrees and the seed. Without the look for a place for all, the first of each
# row got nobody and the last four a short pack.
const POSES := {
	"park_dam": [Vector4i(256, 430, 332, 35), Vector4i(240, 86, 23, 45), Vector4i(-228, 592, 167, 49), Vector4i(51, 702, 110, 52), Vector4i(-236, 496, 164, 58), Vector4i(221, 181, 9, 66), Vector4i(-11, 349, 211, 25), Vector4i(12, 483, 51, 53), Vector4i(106, 402, 293, 57), Vector4i(210, 64, 348, 62)],
	"park_flume": [Vector4i(504, 415, 332, 35), Vector4i(-755, 626, 167, 49), Vector4i(-30, 770, 110, 52), Vector4i(-775, 501, 164, 58), Vector4i(512, 361, 306, 84), Vector4i(-525, -765, 278, 98), Vector4i(-148, 24, 105, 10), Vector4i(-19, -201, 108, 31), Vector4i(-148, -36, 120, 156), Vector4i(90, 175, 88, 243)],
	"park_pit": [Vector4i(340, 129, 332, 35), Vector4i(-445, 285, 167, 49), Vector4i(7, 392, 110, 52), Vector4i(-457, 193, 164, 58), Vector4i(345, 88, 306, 84), Vector4i(-301, -749, 278, 98), Vector4i(314, -204, 23, 45), Vector4i(79, -707, 306, 56), Vector4i(-362, -710, 288, 85), Vector4i(69, -198, 213, 114)],
	"park_sinkhole": [Vector4i(267, 185, 332, 35), Vector4i(246, -127, 23, 45), Vector4i(-363, 332, 167, 49), Vector4i(0, 433, 110, 52), Vector4i(-372, 245, 164, 58), Vector4i(271, 147, 306, 84), Vector4i(-26, 45, 259, 3), Vector4i(-280, -550, 8, 21), Vector4i(83, 63, 15, 30), Vector4i(210, 11, 160, 38)],
	"park_islands": [Vector4i(371, 367, 332, 35), Vector4i(346, -66, 23, 45), Vector4i(-365, 571, 167, 49), Vector4i(59, 710, 110, 52), Vector4i(-377, 450, 164, 58), Vector4i(375, 314, 306, 84), Vector4i(-60, 580, 303, 24), Vector4i(-62, -670, 350, 47), Vector4i(318, 54, 9, 66), Vector4i(-312, -619, 169, 121)],
	"park_crown": [Vector4i(585, 385, 332, 35), Vector4i(-577, 590, 167, 49), Vector4i(92, 730, 110, 52), Vector4i(-595, 468, 164, 58), Vector4i(593, 331, 306, 84), Vector4i(-365, -766, 278, 98), Vector4i(76, 409, 158, 23), Vector4i(88, 16, 167, 88), Vector4i(134, -704, 259, 208), Vector4i(-545, 319, 184, 323)],
}

var _t := T.new("horde_shape_test")


# One horde on open ground: the ball, the machines that came and drive to it, and those that stay where they are.
class Field:
	var director: Director
	var ball := Vector2.ZERO
	var velocity := Vector2.ZERO
	var near: Array[Vector2] = []
	var parked: Array[Vector2] = []
	# The packs that were sent in the last step, each as the arrivals it stands for.
	var sent: Array[Array] = []
	var most := 0
	var rolled_m := 0.0
	# So many machines of this horde were sent.
	var came := 0
	var _seen := -1

	func _init(row: Dictionary, seed_value: int) -> void:
		director = Director.new(seed_value)
		director.author(row, ParkDefs)
		director.play_rect = Rect2(-3000.0, -3000.0, 6000.0, 6000.0)
		director.rhythm = Rhythm.new(seed_value)
		director.land_every = LAND_EVERY
		var _called := director.call_horde(ball)

	func step() -> void:
		ball += velocity * STEP
		rolled_m += velocity.length() * STEP
		director.packs_near = 0
		director.pack_near = false
		var held := 0
		for spot: Vector2 in near + parked:
			director.tell_pack(spot, ball)
			held += int(spot.distance_to(ball) <= Director.HOLD_M)
		director.alive_in_all = near.size() + parked.size()
		var due := director.advance(STEP, held, ball, velocity, AHEAD)
		var fresh := {}
		for arrival: Dictionary in director.arrivals:
			var pack: int = arrival["pack"]
			if pack > _seen:
				var mates: Array = fresh.get_or_add(pack, [])
				mates.append(arrival.duplicate())
		sent.clear()
		for pack: int in fresh:
			var mates: Array = fresh[pack]
			sent.append(mates)
			came += mates.size()
			_seen = maxi(_seen, pack)
			rolled_m = 0.0
		for i in near.size():
			near[i] = near[i].move_toward(ball, DRIVE_MS * STEP)
		for spawn: Dictionary in due:
			var at: Vector2 = spawn["at"]
			near.append(at)
		most = maxi(most, near.size() + parked.size() + director.arrivals.size())

	func leave(many: int) -> void:
		near = near.slice(0, many)

	# Only these are left. They stay so many metres from the ball, each on another side.
	func park(metres: Array[float]) -> void:
		near.clear()
		parked.clear()
		for i in metres.size():
			parked.append(ball + Vector2.from_angle(TAU * i / metres.size()) * metres[i])

	# Steps until somebody is sent, INF when nobody was within `seconds`.
	func next_s(seconds: float) -> float:
		for i in ceili(seconds / STEP):
			step()
			if not sent.is_empty():
				return (i + 1) * STEP
		return INF

	# Steps until everybody on the way has landed and the gap after it is over. Answers how many packs were sent meanwhile.
	func settle() -> int:
		var packs := 0
		while not director.arrivals.is_empty():
			step()
			packs += sent.size()
		for _i in ceili(SOON_S / STEP):
			step()
			packs += sent.size()
		return packs

	# To the let-up: both packs of the rise have landed and `many` machines are left near the ball.
	func let_up(many: int) -> void:
		step()
		var _first := settle()
		leave(RISE_LEFT)
		var _second_s := next_s(SOON_S)
		while not director.arrivals.is_empty():
			step()
		leave(many)

	func sizes() -> Array[int]:
		var out: Array[int] = []
		for pack: Array in sent:
			out.append(pack.size())
		return out

	# Two whole packs whose marks stand as long as a horde's sign.
	func is_peak() -> bool:
		return sent.size() == 2 and sizes().all(_whole) and sent.all(_long_marks)

	static func _whole(many: int) -> bool:
		return many >= 5 and many <= 7

	static func _long_marks(pack: Array) -> bool:
		return pack.all(func(a: Dictionary) -> bool:
			var lead: float = a.get("lead", 0.0)
			var left: float = a["left"]
			return is_equal_approx(lead, Rhythm.SIGN_S) and is_equal_approx(left, Rhythm.SIGN_S))

	func rests() -> bool:
		return director.rhythm.phase in [Rhythm.Phase.REST, Rhythm.Phase.BUILD]


func _initialize() -> void:
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var row: Array = PLANTS[plant]
			var path: String = row[0]
			var line: String = row[1]
			var instead: String = row[2]
			var script: GDScript = load(path)
			assert(script.source_code.contains(line), "the planted line is gone")
			script.source_code = script.source_code.replace(line, instead)
			var reloaded := script.reload()
			assert(reloaded == OK, "the plant does not compile")
	_rises()
	_lets_up()
	_far_ones_hold_nothing_up()
	_rolls_on()
	_drops()
	_drops_when_full()
	_peaks()
	_room()
	_asks_for_room()
	_in_the_parks()
	_with_broken_camps()
	_out_of_a_camp()
	quit(_t.verdict())


func _fields() -> Array[Field]:
	var out: Array[Field] = []
	for row: Dictionary in ParkDefs.DEFS:
		for seed_value in SEEDS:
			out.append(Field.new(row, seed_value))
	return out


func _none_wrong(label: String, wrong: Array) -> void:
	var _told := _t.check(label, wrong.is_empty(), "%d wrong: %s" % [wrong.size(), wrong.slice(0, 5)])


func _rises() -> void:
	var first := []
	var early := []
	var second := []
	for field: Field in _fields():
		field.step()
		var sizes := field.sizes()
		var more := field.settle()
		if sizes.size() != 1 or not Field._whole(sizes[0]) or more > 0:
			first.append([sizes, more])
		field.leave(RISE_LEFT + 1)
		# The pack may be no larger than that, and then nobody has fallen yet.
		var early_s := field.next_s(5.0)
		if early_s < INF:
			early.append(snappedf(early_s, 0.01))
		field.leave(RISE_LEFT)
		var second_s := field.next_s(SOON_S)
		if second_s == INF or field.sent.size() != 1:
			second.append([second_s, field.sizes()])
	_none_wrong("a horde begins with one pack", first)
	_none_wrong("with %d of it left near the ball no second comes" % (RISE_LEFT + 1), early)
	_none_wrong("with %d left the second comes, one pack" % RISE_LEFT, second)


func _lets_up() -> void:
	var came := []
	var lasted := INF
	var few := []
	for field: Field in _fields():
		field.let_up(FEW + 1)
		var steps := 0
		while not field.rests() and steps * STEP < WHOLE_S:
			field.step()
			steps += 1
			if not field.sent.is_empty():
				came.append([snappedf(steps * STEP, 0.01), field.sizes()])
				break
		lasted = minf(lasted, steps * STEP)
	_none_wrong("with %d alive near a ball that stands still nobody comes to the end of the horde" % (FEW + 1), came)
	var _told := _t.check("and it lasts long enough to say so", lasted >= 25.0, "%.1f s" % lasted)
	for field: Field in _fields():
		field.let_up(FEW)
		# One more lives, but out of the ball's reach.
		field.parked.append(field.ball + Vector2(NEAR_M + 5.0, 0.0))
		if field.next_s(SOON_S) == INF or not field.sent.all(Field._long_marks):
			few.append(field.sizes())
	_none_wrong("with %d left within %d m the peak comes" % [FEW, int(NEAR_M)], few)


# Those who stay far off, where the ball has no target.
func _far_ones_hold_nothing_up() -> void:
	var late := []
	var early := []
	var far_off := []
	var held := []
	var on := []
	for field: Field in _fields():
		# Nobody is near while the second pack is on its way. That time does not count.
		field.step()
		var _first := field.settle()
		field.leave(0)
		var _second_s := field.next_s(SOON_S)
		while not field.director.arrivals.is_empty():
			field.step()
		field.park(FAR_OFF)
		var peak_s := field.next_s(WHOLE_S)
		if peak_s > BARE_S + 1.0 or not field.is_peak():
			late.append([snappedf(peak_s, 0.01), field.sizes()])
		if peak_s < BARE_S - STEP * 2.0:
			early.append(snappedf(peak_s, 0.01))
		for pack: Array in field.sent:
			var first: Dictionary = pack[0]
			var at: Vector2 = first["at"]
			var metres := at.distance_to(field.ball)
			if metres < BARE_FROM_M or metres > BARE_TO_M:
				far_off.append(snappedf(metres, 0.1))
	for field: Field in _fields():
		field.let_up(FEW + 1)
		field.park([CLOSE_M - 1.0, 70.0, 80.0, 90.0])
		var came_s := field.next_s(BARE_S * 4.0)
		if came_s < INF or field.rests():
			held.append([snappedf(came_s, 0.01), field.sizes()])
	for field: Field in _fields():
		# One stays with the ball until everybody has come.
		var steps := 0
		while (field.came < Director.HORDE_COUNT or not field.director.arrivals.is_empty()) and steps * STEP < WHOLE_S:
			field.step()
			field.leave(1)
			steps += 1
		field.park(FAR_OFF)
		var began := field.rests()
		var rest_s := 0.0
		while not field.rests() and rest_s < WHOLE_S:
			field.step()
			rest_s += STEP
		if began or field.came < Director.HORDE_COUNT or rest_s > REST_SOON_S or rest_s < BARE_S - STEP * 2.0:
			on.append([field.came, snappedf(rest_s, 0.01)])
	for mps: float in [10.0, 20.0, 30.0]:
		var short := []
		for field: Field in _fields():
			field.let_up(FEW + 1)
			field.velocity = AHEAD * mps
			field.near.clear()
			var sent := 0
			var steps := 0
			var landed := []
			while (sent == 0 or not field.director.arrivals.is_empty()) and steps * STEP < BARE_S * 4.0:
				field.park(FAR_OFF)
				field.step()
				steps += 1
				for pack: Array in field.sent:
					sent += pack.size()
				for at: Vector2 in field.near:
					landed.append(snappedf(at.distance_to(field.ball), 0.1))
			if landed.size() != sent or sent < Director.HORDE_PACK.x * 2 or landed.min() < LANDS_FROM_M or landed.max() > LANDS_TO_M:
				short.append([sent, landed])
		_none_wrong("before a ball at %d m/s too both packs land whole, %d to %d m from it" % [int(mps), int(LANDS_FROM_M), int(LANDS_TO_M)], short)
	_none_wrong("with %d left who stay 60 to 90 m away the peak comes, within a second after %d s" % [FEW + 1, int(BARE_S)], late)
	_none_wrong("and not before nobody was within %d m for %d s" % [int(CLOSE_M), int(BARE_S)], early)
	_none_wrong("and it lands where the ball has a target at once, the first of each pack %d to %d m away" % [int(BARE_FROM_M), int(BARE_TO_M)], far_off)
	_none_wrong("with one of the %d at %d m nobody comes" % [FEW + 1, int(CLOSE_M) - 1], held)
	_none_wrong("a horde that has sent everybody rests within %d s when its last %d stay 60 to 90 m away" % [int(REST_SOON_S), FEW + 1], on)


func _rolls_on() -> void:
	var early := []
	var late := []
	var thin := []
	for field: Field in _fields():
		field.velocity = AHEAD * ROLL_MS
		field.let_up(FEW + 1)
		var from := field.rolled_m
		while field.sent.is_empty() and from < ROLLS_ON_M * 2.0:
			field.step()
			if field.sent.is_empty():
				from = field.rolled_m
		if from < ROLLS_ON_M - 1.0:
			early.append(roundi(from))
		elif from > ROLLS_ON_M + 1.0 or not field.sent.all(Field._long_marks):
			late.append([roundi(from), field.sizes()])
		if not field.is_peak():
			thin.append(field.sizes())
	_none_wrong("a ball that takes %d along meets nobody new before %d m since the last pack" % [FEW + 1, int(ROLLS_ON_M)], early)
	_none_wrong("and the peak then", late)
	_none_wrong("which is two whole packs, with %d alive" % (FEW + 1), thin)


func _drops() -> void:
	var wrong := []
	var thin := []
	for field: Field in _fields():
		field.let_up(FEW + 1)
		field.director.horde_drops()
		if field.next_s(SOON_S) == INF or not field.sent.all(Field._long_marks):
			wrong.append(field.sizes())
		if not field.is_peak():
			thin.append(field.sizes())
	_none_wrong("the table's peak brings the peak of the horde, with %d alive" % (FEW + 1), wrong)
	_none_wrong("and that is two whole packs, with %d alive" % (FEW + 1), thin)


# The table comes to its peak while there is no room for anybody. The peak comes once there is.
func _drops_when_full() -> void:
	var wrong := []
	for field: Field in _fields():
		field.let_up(FEW + 1)
		while field.near.size() < Director.HORDE_ROOM - 2:
			field.near.append(field.ball + Vector2(10.0, 0.0))
		field.director.horde_drops()
		var full_s := field.next_s(5.0)
		field.leave(0)
		var then_s := field.next_s(5.0)
		if full_s < INF or then_s == INF or not field.is_peak():
			wrong.append([full_s, then_s, field.sizes()])
	_none_wrong("a peak of the table that finds the park full comes when there is room", wrong)


func _peaks() -> void:
	for left: int in [FEW, 0]:
		var wrong := []
		var refills := []
		for field: Field in _fields():
			field.let_up(left)
			# With nobody left at all the horde goes on all the same: more of it is to come.
			var _peak_s := field.next_s(SOON_S)
			if not field.is_peak():
				wrong.append(field.sizes())
			var more := field.settle()
			field.leave(FEW * 2 + 2)
			var refill_s := field.next_s(SOON_S)
			if refill_s == INF or field.sent.size() != 1:
				refills.append([more, refill_s, field.sizes()])
		_none_wrong("the peak is two whole packs at once, marked %d s ahead, with %d left" % [int(Rhythm.SIGN_S), left], wrong)
		_none_wrong("after it one pack at a time comes as soon as it has room, with %d left before" % left, refills)


# Some machines stand far off, where only the count of all living ones knows them. The near ones fall one by one.
func _room() -> void:
	var most := 0
	var least := 99
	var packs := 0
	for far: int in [0, 3, 5]:
		for fall_s: float in [0.1, 0.6]:
			for field: Field in _fields():
				for i in far:
					field.parked.append(Vector2(-400.0 - 10.0 * i, 0.0))
				var steps := 0
				field.step()
				while not field.rests() and steps * STEP < WHOLE_S:
					steps += 1
					field.step()
					packs += field.sent.size()
					if steps % roundi(fall_s / STEP) == 0:
						field.leave(maxi(0, field.near.size() - 1))
				most = maxi(most, field.most)
				least = mini(least, field.most)
	var _told := _t.check("never more than %d alive and on the way at once" % Director.HORDE_ROOM, Director.HORDE_ROOM == 14 and most <= 14 and least >= 10 and packs > 400,
		"%d at most, %d in the emptiest horde, %d packs" % [most, least, packs])


# The world sends the far ones away only when it is asked. With them there is room for one pack, not for two.
func _asks_for_room() -> void:
	var wrong := []
	for field: Field in _fields():
		field.let_up(FEW + 1)
		for i in FEW + 1:
			field.parked.append(field.ball + Vector2(-400.0 - 10.0 * i, 0.0))
		for i in LOOK_EVERY * 2:
			field.step()
			if i % LOOK_EVERY == 0 and field.director.horde_wants_room():
				field.parked.clear()
		field.leave(FEW)
		var _peak_s := field.next_s(SOON_S)
		if not field.is_peak():
			wrong.append([field.parked.size(), field.sizes()])
	_none_wrong("with %d near and %d left far behind, who go when asked, the peak is two whole packs" % [FEW + 1, FEW + 1], wrong)


func _in_the_parks() -> void:
	for row: Dictionary in ParkDefs.DEFS:
		var map_id: String = row["map"]
		var poses: Array = POSES.get(map_id, [])
		var map: RefCounted = Director.read_park(map_id)["map"]
		var ground: Rect2 = map.get("play_rect")
		var wrong := []
		for pose: Vector4i in poses:
			var director := Director.new(pose.w)
			director.author(row, ParkDefs)
			director.use_row(row)
			director.threat = row["threat"]
			director.play_rect = ground
			director.rhythm = Rhythm.new(pose.w)
			var ball := Vector2(pose.x, pose.y)
			var _called := director.call_horde(ball)
			var _due := director.advance(STEP, 0, ball, Vector2.ZERO, Vector2.from_angle(deg_to_rad(pose.z)))
			if not Field._whole(director.arrivals.size()):
				wrong.append([pose, director.arrivals.size()])
		var _told := _t.check("%s: a whole pack from every pose" % map_id, not poses.is_empty() and wrong.is_empty(),
			"%d of %d got fewer than 5, as [pose, machines]: %s" % [wrong.size(), poses.size(), wrong.slice(0, 4)])


# The places of those who no longer come go to others.
func _with_broken_camps() -> void:
	var wrong := []
	var tried := 0
	for row: Dictionary in ParkDefs.DEFS:
		var map_id: String = row["map"]
		var map: RefCounted = Director.read_park(map_id)["map"]
		var camps := Director.new(0)
		camps.use_row(row)
		var ids: Array = camps.homes.map(func(home: Dictionary) -> String: return home["id"])
		for pose: Vector4i in POSES.get(map_id, []):
			for one in ids.size():
				for other in range(one, ids.size()):
					var director := Director.new(pose.w)
					director.author(row, ParkDefs)
					director.use_row(row)
					director.threat = row["threat"]
					director.play_rect = map.get("play_rect")
					director.rhythm = Rhythm.new(pose.w)
					for id: String in [ids[one], ids[other]]:
						var _broken := director.break_home(id)
					var ball := Vector2(pose.x, pose.y)
					var _called := director.call_horde(ball)
					var _due := director.advance(STEP, 0, ball, Vector2.ZERO, Vector2.from_angle(deg_to_rad(pose.z)))
					tried += 1
					if not Field._whole(director.arrivals.size()):
						wrong.append([map_id, ids[one], ids[other], director.arrivals.size()])
	_none_wrong("with any two camps of a park broken a horde still begins with a whole pack", wrong if tried > 0 else ["none tried"])


# Every camp of the parks in turn has its crew ready as the horde is called, with the ball on either side of it.
func _out_of_a_camp() -> void:
	var began := 0
	var wrong := []
	for row: Dictionary in ParkDefs.DEFS:
		var map_id: String = row["map"]
		var map: RefCounted = Director.read_park(map_id)["map"]
		var camps := Director.new(0)
		camps.use_row(row)
		for home: Dictionary in camps.homes:
			var id: String = home["id"]
			var post: Vector2 = camps.home_post(home)["at"]
			for side: float in [CAMP_M, -CAMP_M]:
				var director := Director.new(began)
				director.author(row, ParkDefs)
				director.use_row(row)
				director.threat = row["threat"]
				director.play_rect = map.get("play_rect")
				director.rhythm = Rhythm.new(began)
				director.stage_time = CAMPS_OPEN_S
				director.set_home_timer(id, 0.0)
				var ball := post + Vector2(0.0, side)
				var _called := director.call_horde(ball)
				var _due := director.advance(STEP, 0, ball, Vector2.ZERO, Vector2(0.0, -signf(side)))
				if director.arrivals.is_empty() or not director.arrivals[0].has("home"):
					continue
				began += 1
				var packs := {}
				for arrival: Dictionary in director.arrivals:
					packs[arrival["pack"]] = int(packs.get(arrival["pack"], 0)) + 1
				var sizes: Array = packs.values()
				# The whole one is the last: nobody comes on top of it.
				var last: int = sizes[-1]
				if sizes.size() < 2 or not Field._whole(last):
					wrong.append([map_id, id, side, sizes])
	var _told := _t.check("a horde that begins with a camp's few brings a whole pack with them", began >= 6 and wrong.is_empty(),
		"%d began so, %d wrong, as [park, camp, side, groups]: %s" % [began, wrong.size(), wrong.slice(0, 4)])
