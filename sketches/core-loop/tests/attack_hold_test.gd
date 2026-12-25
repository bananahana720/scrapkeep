extends SceneTree

# AttackBudget.hold_new: for at most three seconds nobody starts a new attack. What is under way goes on, and the hold
# ends by itself. AttackBudget.make_peace holds as long as it says, and a new stage ends it.

const T := preload("res://tests/support/t.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")

var _t := T.new("attack_hold_test")


func _initialize() -> void:
	_run()


func _unit() -> Node3D:
	var unit := Node3D.new()
	root.add_child(unit)
	return unit


# The book's clock is moved on by whoever watches the ball, once a tick.
func _roll(seconds: float, speed: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		LandingBook.watch(Vector3.ZERO, speed, false, 1)


func _run() -> void:
	await process_frame
	for speed: float in [20.0, 0.0]:
		var ball := "rolling ball" if speed > 0.0 else "slow ball"
		AttackBudget.reset_tree(self)
		await _roll(4.0, speed)
		_t.eq(ball + ": the book agrees", LandingBook.slow(), speed == 0.0)
		var busy := _unit()
		busy.add_to_group(AttackBudget.ATTACKING)
		var fresh := _unit()
		var lobber := _unit()
		var elite := _unit()
		AttackBudget.hold_new(3.0)
		_t.check(ball + ": an attack under way goes on", AttackBudget.ask(busy, 1.0))
		_t.check(ball + ": no new attack", not AttackBudget.ask(fresh, 1.0))
		_t.check(ball + ": no new shell or dive", not AttackBudget.ask_if_slow(lobber, 1.0))
		_t.check(ball + ": no new elite blow", not AttackBudget.ask_elite(elite, 1.0))
		await _roll(2.0, speed)
		_t.check(ball + ": still held after 2 s", not AttackBudget.ask(fresh, 1.0))
		AttackBudget.hold_new(30.0)
		await _roll(0.8, speed)
		_t.check(ball + ": held to the end", not AttackBudget.ask_elite(elite, 1.0))
		await _roll(0.3, speed)
		busy.remove_from_group(AttackBudget.ATTACKING)
		var started := false
		var waited := 0
		for i in 240:
			await _roll(0.01, speed)
			started = started or AttackBudget.ask(fresh, 1.0)
			if started:
				waited = i
				break
		_t.check(ball + ": then it starts, a second call did not stretch it", started and waited < 100, "%d ticks" % waited)
		for unit in [busy, fresh, lobber, elite]:
			AttackBudget.release(unit)
			unit.free()
	AttackBudget.hold_new(3.0)
	AttackBudget.reset_tree(self)
	var after := _unit()
	_t.check("a reset clears it", AttackBudget.ask_if_slow(after, 1.0))
	AttackBudget.make_peace(8.0)
	await _roll(7.8, 20.0)
	_t.check("a peace lasts all its 8 s", AttackBudget.at_peace() and not AttackBudget.ask_if_slow(after, 1.0))
	await _roll(0.4, 20.0)
	_t.check("and not longer", not AttackBudget.at_peace())
	AttackBudget.make_peace(8.0)
	AttackBudget.reset_tree(self)
	_t.check("a new stage begins without it", not AttackBudget.at_peace())
	after.free()
	quit(_t.verdict())
