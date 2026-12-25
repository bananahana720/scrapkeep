# smoke: timeout=90s fixed-fps=90
extends SceneTree

# A machine whose booked landing goes by loses its place to the next one, whether its pack kept it waiting or it
# was knocked about and could not ask. It may not come back on top of a full book: a stopped ball never has more
# blows booked on it than the stage allows. The machine still strikes, later, and with its full warning.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const LEAD := 0.6
const PACK := 7
const PATIENCE_S := 20.0

# As much of a machine as the queue asks for.
class Machine extends Node3D:
	var kind := "chaser"


var _t := T.new("overdue_booking_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await physics_frame
	var before := Engine.physics_ticks_per_second
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		await _one_too_late("%d Hz, its pack is at it" % rate, true)
		await _one_too_late("%d Hz, no pack, held up" % rate, false)
	Engine.physics_ticks_per_second = before
	quit(_t.verdict())


func _one_too_late(label: String, in_a_pack: bool) -> void:
	AttackBudget.reset_tree(self)
	var rules: Dictionary = LandingBook.STAGES[0]
	var cap := int(rules.attackers)
	await _stand(LandingBook.STOPPED_AFTER + 0.1)
	var units: Array[Node3D] = []
	for i in cap + 1:
		units.append(_machine())
	var late := units[0]
	var next := units[cap]
	var mates: Array[Node3D] = []
	if in_a_pack:
		late.set_meta(AttackBudget.PACK_META, PACK)
	# As many of its pack as may are at it already, so it is not this one's turn.
	for i in AttackBudget.MARKS_OF_A_PACK if in_a_pack else 0:
		var mate := _machine()
		mate.set_meta(AttackBudget.PACK_META, PACK)
		mate.add_to_group(AttackBudget.ATTACKING)
		mates.append(mate)
	for i in cap:
		AttackBudget.ask(units[i], LEAD)
		await _stand(0.0)
	_t.eq(label + ": the book on a stopped ball is full", [LandingBook.stopped(), LandingBook.pending()], [true, cap])

	var began := false
	while not LandingBook.passed(late):
		# Whoever is held up does not ask at all.
		if in_a_pack:
			began = AttackBudget.ask(late, LEAD) or began
		await _stand(0.0)
	_t.check(label + ": it lets its landing go by", not began)
	AttackBudget.ask(next, LEAD)
	_t.eq(label + ": the next one takes the free place", [LandingBook.entry_of(next).is_empty(), LandingBook.pending()], [false, cap])

	for mate in mates:
		AttackBudget.release(mate)
	var most := 0
	var landing := -1.0
	var told := 0.0
	var notice := -1.0
	var left := units.duplicate()
	for i in ceili(PATIENCE_S * Engine.physics_ticks_per_second):
		for unit in units:
			if unit not in left:
				continue
			if unit.is_in_group(AttackBudget.ATTACKING):
				if LandingBook.passed(unit):
					LandingBook.landed()
					AttackBudget.release(unit)
					left.erase(unit)
				continue
			var starts := AttackBudget.ask(unit, LEAD)
			if unit == late:
				var at := float(LandingBook.entry_of(late).get("tick", landing))
				if at != landing:
					landing = at
					told = LandingBook.now()
				if starts:
					notice = LandingBook.seconds(landing - told)
			most = maxi(most, LandingBook.pending())
		if left.is_empty():
			break
		await _stand(0.0)
	_t.check(label + ": never more booked than the stage allows", most <= cap, "%d of %d" % [most, cap])
	_t.check(label + ": the late one still strikes, and so do the others", left.is_empty(), "%d never did" % left.size())
	_t.check(label + ": its new landing is known for the full warning", notice >= float(rules.warn) - 0.02,
		"%.2f s, the row says %.2f" % [notice, rules.warn])
	AttackBudget.reset_tree(self)
	for unit in units + mates:
		unit.free()


func _machine() -> Node3D:
	var unit := Machine.new()
	root.add_child(unit)
	return unit


func _stand(seconds: float) -> void:
	for i in maxi(1, ceili(seconds * Engine.physics_ticks_per_second)):
		await physics_frame
		LandingBook.watch(Vector3.ZERO, 0.0, false, 1)
