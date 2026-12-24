# smoke: timeout=60s fixed-fps=90
extends SceneTree

# In the first stage the blows booked on a slow ball land further apart than any two hits have to. A
# rolling ball knows only the short gap: after it the next hit counts again. Every later stage keeps one gap.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const LEAD := 0.6

var _t := T.new("slow_gap_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await physics_frame
	var units: Array[Node3D] = []
	for i in 3:
		var unit := Node3D.new()
		root.add_child(unit)
		units.append(unit)
	for stage in range(1, LandingBook.STAGES.size() + 1):
		var row: Dictionary = LandingBook.STAGES[stage - 1]
		AttackBudget.reset_tree(self)
		await _watch(stage, 0.0, LandingBook.SLOW_AFTER + 0.1)
		_t.check("stage %d: the ball counts as slow" % stage, LandingBook.slow(), "slow %s" % LandingBook.slow())
		var lands: Array[float] = []
		for unit in units:
			LandingBook.reserve(unit, LEAD)
			lands.append(float(LandingBook.entry_of(unit).tick))
		lands.sort()
		var apart := LandingBook.seconds(minf(lands[1] - lands[0], lands[2] - lands[1]))
		var want := float(row.get("slow_gap", row.gap))
		_t.check("stage %d: blows booked on a slow ball keep their gap" % stage, absf(apart - want) < 0.03,
			"%.2f s apart, the row says %.2f" % [apart, want])
		_t.check("stage %d: only the first stage spreads them" % stage, (want > float(row.gap)) == (stage == 1),
			"%.2f against %.2f" % [want, row.gap])

		AttackBudget.reset_tree(self)
		await _watch(stage, 14.0, 0.2)
		LandingBook.landed()
		var shut := not LandingBook.open()
		await _watch(stage, 14.0, float(row.gap) + 0.05)
		_t.check("stage %d: a rolling ball can be hit again after the short gap" % stage, shut and LandingBook.open(),
			"shut at first %s, open after %.2f s %s" % [shut, float(row.gap) + 0.05, LandingBook.open()])
	AttackBudget.reset_tree(self)
	for unit in units:
		unit.free()
	quit(_t.verdict())


func _watch(stage: int, speed: float, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		LandingBook.watch(Vector3.ZERO, speed, false, stage)
