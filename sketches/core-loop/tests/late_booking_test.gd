# smoke: timeout=90s fixed-fps=90
extends SceneTree

# A booked machine that starts a little late lands a little late and keeps its place in the order. Whoever is
# booked behind it moves back just enough to keep the gap between two blows, and a blow already on its way is
# never moved. So a ball that stands still in the first park is not left alone because everybody is a little
# late. Against LandingBook and AttackBudget, at 60, 90 and 120 physics ticks a second:
#   round       machines that decide only every 16 ticks, ones held up for 0.15 s each time, both with packs, and
#               three alone that are all late by 0.27 s: never 5 s without a blow, and nobody waits for ever
#   order       one late machine lands first all the same, and the others move back by no more than its delay
#   on_its_way  a slow blow that has started stays where it is, and the late one lands one gap after it
#   last_hit    a hit nobody booked, just before a machine starts on time: it lands one gap after that hit
#   gives_up    one that gives up or dies before its blow leaves no hole: those behind it move up by one gap, never
#               to sooner than the full warning, and a blow on its way does not move
#   big         the blow of a machine too big to wait stays where it is before its warning too

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const LEAD := 0.6
const QUIET_S := 5.0
const ROUND_S := 40.0
const CROWD := 6
# The slowest machine that can attack decides every so many ticks.
const STRIDE := 16
const HELD_S := 0.15
const LONGEST_HELD_S := 0.27
# From one blow to the next booking of the same machine.
const REST_S := 1.0

# As much of a machine as the queue asks for.
class Machine extends Node3D:
	var kind := "chaser"


var _t := T.new("late_booking_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await physics_frame
	var before := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _round("%d Hz, far machines" % rate, STRIDE, 0.0, CROWD, 0)
		await _round("%d Hz, held up" % rate, 1, HELD_S, CROWD, 0)
		await _round("%d Hz, both, in packs" % rate, STRIDE, HELD_S, CROWD, 3)
		await _round("%d Hz, three, all late" % rate, 1, LONGEST_HELD_S, 3, 0)
		await _order("%d Hz, one late" % rate)
		await _on_its_way("%d Hz, one late behind a slow blow" % rate)
		await _last_hit("%d Hz, on time after a hit" % rate)
		for how in ["gives up", "dies"]:
			await _gives_up("%d Hz, one %s" % [rate, how], how == "dies")
		await _big("%d Hz, late beside a big one" % rate)
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _round(label: String, stride: int, held_s: float, count: int, pack_of: int) -> void:
	AttackBudget.reset_tree(self)
	var rules: Dictionary = LandingBook.STAGES[0]
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = []
	for i in count:
		units.append(_machine())
		if pack_of > 0:
			units[i].set_meta(AttackBudget.PACK_META, i / pack_of)
	var rests := {}
	var due_since := {}
	var told := {}
	var landings := {}
	var hits: Array[float] = []
	var blows_of := {}
	var most := 0
	var notice := INF
	var moved_on_its_way := 0
	var warned := INF
	var starts := {}
	var began_at := LandingBook.now()
	for tick in ceili(ROUND_S * Engine.physics_ticks_per_second):
		var now := LandingBook.now()
		for i in units.size():
			var unit := units[i]
			if unit.is_in_group(AttackBudget.ATTACKING):
				var at := float(LandingBook.entry_of(unit).tick)
				moved_on_its_way += int(at != float(landings[unit]))
				if now >= at:
					warned = minf(warned, LandingBook.seconds(now - float(starts[unit])))
					hits.append(now)
					blows_of[i] = int(blows_of.get(i, 0)) + 1
					LandingBook.landed()
					AttackBudget.release(unit)
					rests[unit] = now + LandingBook.ticks(REST_S)
					due_since.erase(unit)
				continue
			if now < float(rests.get(unit, -INF)) or tick % stride != i % stride:
				continue
			if LandingBook.due(unit, LEAD):
				if now < float(due_since.get_or_add(unit, now)) + LandingBook.ticks(held_s):
					continue
			var had := not LandingBook.entry_of(unit).is_empty()
			var goes := AttackBudget.ask(unit, LEAD)
			if not had and not LandingBook.entry_of(unit).is_empty():
				told[unit] = now
			if goes:
				landings[unit] = float(LandingBook.entry_of(unit).tick)
				starts[unit] = now
				notice = minf(notice, LandingBook.seconds(float(landings[unit]) - float(told[unit])))
		most = maxi(most, LandingBook.pending())
		await _stand(0.0)
	var quiet := 0.0
	var closest := INF
	var last := began_at
	for at in hits + [LandingBook.now()]:
		quiet = maxf(quiet, LandingBook.seconds(at - last))
		last = at
	for i in range(1, hits.size()):
		closest = minf(closest, LandingBook.seconds(hits[i] - hits[i - 1]))
	_t.check(label + ": never 5 s without a blow", quiet < QUIET_S, "%.2f s at most, %d blows" % [quiet, hits.size()])
	_t.check(label + ": every machine gets its blow", blows_of.size() == count, str(blows_of))
	_t.check(label + ": no two blows closer than the row says", closest >= float(rules.slow_gap) - 0.001,
		"%.3f s, the row says %.2f" % [closest, rules.slow_gap])
	_t.check(label + ": never more booked than the stage allows", most <= int(rules.attackers), "%d of %d" % [most, rules.attackers])
	_t.check(label + ": every blow is known for the full warning", notice >= float(rules.warn) - 0.001,
		"%.2f s, the row says %.2f" % [notice, rules.warn])
	_t.check(label + ": every blow takes its whole wind-up", warned >= LEAD - 0.001, "%.2f of %.2f s" % [warned, LEAD])
	_t.eq(label + ": no blow on its way is moved", moved_on_its_way, 0)
	_free(units)


func _order(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = [_machine(), _machine(), _machine()]
	for unit in units:
		AttackBudget.ask(unit, LEAD)
		await _stand(0.0)
	var booked := _landings(units)
	while LandingBook.now() < booked[0] - LandingBook.ticks(LEAD) + LandingBook.ticks(HELD_S):
		await _stand(0.0)
	var goes := AttackBudget.ask(units[0], LEAD)
	var after := _landings(units)
	var late := LandingBook.ticks(HELD_S)
	_t.check(label + ": it goes at once", goes)
	_t.eq(label + ": all three land later by its delay and no more", [after[0] - booked[0], after[1] - booked[1], after[2] - booked[2]],
		[late, late, late])
	_free(units)


func _on_its_way(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = [_machine(), _machine(), _machine()]
	var gap := LandingBook.ticks(LandingBook.STAGES[0].slow_gap)
	# The second blow takes so long to arrive that it starts before the first one does.
	var slow_lead := LEAD + float(LandingBook.STAGES[0].slow_gap) + 0.5
	AttackBudget.ask(units[0], LEAD)
	AttackBudget.ask(units[1], slow_lead)
	await _stand(0.0)
	AttackBudget.ask(units[2], LEAD)
	while not units[1].is_in_group(AttackBudget.ATTACKING):
		AttackBudget.ask(units[1], slow_lead)
		await _stand(0.0)
	var booked := _landings(units)
	_t.check(label + ": the slow blow is on its way before the first machine starts",
		LandingBook.now() < booked[0] - LandingBook.ticks(LEAD) and booked[1] > booked[0], str(booked))
	while LandingBook.now() < booked[0] - LandingBook.ticks(LEAD) + LandingBook.ticks(HELD_S):
		await _stand(0.0)
	var goes := AttackBudget.ask(units[0], LEAD)
	var after := _landings(units)
	_t.eq(label + ": the blow on its way stays", after[1], booked[1])
	_t.eq(label + ": the late one lands one gap after it", [goes, after[0] - after[1]], [false, gap])
	_t.check(label + ": and the one behind keeps the gap to both", after[2] - after[0] >= gap or after[0] - after[2] >= gap and absf(after[2] - after[1]) >= gap,
		str(after))
	_free(units)


func _last_hit(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = [_machine(), _machine()]
	for unit in units:
		AttackBudget.ask(unit, LEAD)
	await _stand(0.0)
	AttackBudget.ask(units[1], LEAD)
	var gap := LandingBook.ticks(LandingBook.STAGES[0].slow_gap)
	while not LandingBook.due(units[0], LEAD):
		await _stand(0.0)
	LandingBook.landed()
	var hit := LandingBook.now()
	var goes := AttackBudget.ask(units[0], LEAD)
	var after := _landings(units)
	_t.eq(label + ": it lands one gap after the hit, and the next one gap after it",
		[goes, after[0] - hit, after[1] - after[0]], [false, gap, gap])
	_free(units)


func _gives_up(label: String, dies: bool) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = [_machine(), _machine(), _machine()]
	for unit in units:
		LandingBook.reserve(unit, LEAD)
	var gap := LandingBook.ticks(LandingBook.STAGES[0].slow_gap)
	var warn := LandingBook.ticks(LandingBook.STAGES[0].warn)
	while not LandingBook.due(units[0], LEAD):
		await _stand(0.0)
	_t.check(label + ": the first is on its way", LandingBook.keeps_gap(units[0], LEAD))
	var booked := _landings(units)
	if dies:
		units.pop_at(1).free()
		LandingBook.pending()
	else:
		LandingBook.cancel(units.pop_at(1))
	var after := _landings(units)
	_t.eq(label + ": the blow on its way stays, the one behind moves up one gap", after, [booked[0], booked[1]])
	# Now the blow on its way is broken off as well: the last one may not come at once.
	LandingBook.cancel(units[0])
	_t.eq(label + ": and never to sooner than the full warning", LandingBook.entry_of(units[1]).tick,
		minf(booked[1], LandingBook.now() + warn))
	_free(units)


func _big(label: String) -> void:
	AttackBudget.reset_tree(self)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = [_machine(), _machine()]
	AttackBudget.ask(units[0], LEAD)
	while not LandingBook.due(units[0], LEAD):
		await _stand(0.0)
	AttackBudget.claim(units[1], LEAD + 1.0)
	var big := float(LandingBook.entry_of(units[1]).tick)
	await _stand(HELD_S)
	var goes := AttackBudget.ask(units[0], LEAD)
	var after := _landings(units)
	_t.eq(label + ": the big blow stays, and the late one lands one gap after it", [goes, after[1], after[0] - after[1]],
		[false, big, LandingBook.ticks(LandingBook.STAGES[0].slow_gap)])
	_free(units)


func _landings(units: Array[Node3D]) -> Array:
	return units.map(func(unit: Node3D) -> float: return float(LandingBook.entry_of(unit).tick))


func _machine() -> Node3D:
	var unit := Machine.new()
	root.add_child(unit)
	return unit


func _free(units: Array[Node3D]) -> void:
	AttackBudget.reset_tree(self)
	for unit in units:
		unit.free()


func _stand(seconds: float) -> void:
	for i in maxi(1, ceili(seconds * Engine.physics_ticks_per_second)):
		await physics_frame
		LandingBook.watch(Vector3.ZERO, 0.0, false, 1)
