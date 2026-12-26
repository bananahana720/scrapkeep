# smoke: timeout=240s fixed-fps=90
extends SceneTree

# In the first, third and fourth stage the blows booked on a slow ball land further apart than any two hits have to. A
# rolling ball knows only the short gap: after it the next hit counts again. The others keep one gap.
# A ball whose player holds on to a wall is no beginner's: it gets the short gap. One that only rolled against
# the wall and stands there gets the long one. Both are read from a real game on the Dam's east wall.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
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
		_t.check("stage %d: only stages 1, 3 and 4 spread them" % stage, (want > float(row.gap)) == (stage in [1, 3, 4]),
			"%.2f against %.2f" % [want, row.gap])

		AttackBudget.reset_tree(self)
		await _watch(stage, 14.0, 0.2)
		LandingBook.landed()
		var shut := not LandingBook.open()
		await _watch(stage, 14.0, float(row.gap) + 0.05)
		_t.check("stage %d: a rolling ball can be hit again after the short gap" % stage, shut and LandingBook.open(),
			"shut at first %s, open after %.2f s %s" % [shut, float(row.gap) + 0.05, LandingBook.open()])
	await _thrown()
	AttackBudget.reset_tree(self)
	await _at_a_wall(units)
	for unit in units:
		unit.free()
	quit(_t.verdict())


# A hit throws a slow ball faster than a slow ball rolls. It stays one all the same, or every hit would open the short
# gap for the next. A ball that still goes a moment later was driven, and one that rolled when it was hit never counts.
func _thrown() -> void:
	for stands in [LandingBook.SLOW_AFTER + 0.1, LandingBook.STOPPED_AFTER + 0.4]:
		AttackBudget.reset_tree(self)
		await _watch(3, 0.0, stands)
		LandingBook.landed()
		await _watch(3, 12.0, LandingBook.THROWN_S - 0.1)
		_t.check("stood %.2f s: a hit that throws the ball leaves it slow" % stands, LandingBook.slow(), "slow %s" % LandingBook.slow())
		await _watch(3, 12.0, 0.2)
		_t.check("stood %.2f s: a ball that drives on is not" % stands, not LandingBook.slow(), "slow %s" % LandingBook.slow())
	AttackBudget.reset_tree(self)
	await _watch(3, 12.0, 0.5)
	LandingBook.landed()
	await _watch(3, 12.0, 0.2)
	_t.check("a hit does not make a rolling ball slow", not LandingBook.slow(), "slow %s" % LandingBook.slow())


	# The way out belongs to the place: a machine that stands in it does not strike.
	for metres in [1.0, 6.0]:
		AttackBudget.reset_tree(self)
		await _watch(3, 0.0, LandingBook.STOPPED_AFTER + 0.4)
		LandingBook.choose_exit(Vector3.ZERO, [Vector3(-5.0, 0.0, 0.0)], func(_yaw: float) -> float: return 100.0)
		LandingBook.landed()
		await _watch(3, 12.0, 0.4, Vector3(metres, 0.0, 0.0))
		_t.check("thrown %.0f m, on its way: the way out stays" % metres, LandingBook.exit_open())
		await _watch(3, 0.0, 0.2, Vector3(metres, 0.0, 0.0))
		_t.check("thrown %.0f m, lying there: the way out is chosen again only far off" % metres, LandingBook.exit_open() == (metres < 3.0))


func _watch(stage: int, speed: float, seconds: float, at := Vector3.ZERO) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		LandingBook.watch(at, speed, false, stage)


func _at_a_wall(units: Array[Node3D]) -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	var source := Intent.Scripted.new()
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 3:
		await physics_frame
	var player = game.player
	var terrain = game.ctx.terrain
	var walls: Array = terrain.map().park.park_rows.filter(func(row): return row.id == "canyon_wall_east")
	var wall: Dictionary = walls.front()
	var foot := float(wall.at[0]) - float(wall.size[0]) * 0.5
	var stands := -1.0
	var holds := -1.0
	var held_by_touch := false
	# From the middle of the wall outwards, until a ball that was rolled against it could take hold there.
	for i in 17:
		var z := float(wall.at[1]) + float((i + 1) / 2) / 18.0 * (-1.0 if i % 2 else 1.0) * float(wall.size[2])
		player.reset_to(Vector3(foot - 4.0, terrain.height(foot - 4.0, z) + 1.2, z))
		for k in 2 * Engine.physics_ticks_per_second:
			player.set_velocity_now(Vector3(5.0, minf(player.state.velocity.y, 0.0), 0.0))
			await physics_frame
		for k in ceili((LandingBook.STOPPED_AFTER + 0.3) * Engine.physics_ticks_per_second):
			player.set_velocity_now(Vector3.ZERO)
			await physics_frame
		held_by_touch = held_by_touch or player.kit.mounted or LandingBook.mounted()
		if not LandingBook.stopped():
			continue
		var apart := _apart(units)
		source.press = {"mount_pressed": true}
		for k in 4:
			await physics_frame
		source.press = {}
		if player.kit.mounted and player.kit.mount_normal.y < 0.5:
			stands = apart
			holds = _apart(units)
			break
		if player.kit.mounted:
			source.press = {"mount_pressed": true}
			await physics_frame
			source.press = {}
	var row: Dictionary = LandingBook.STAGES[0]
	_t.check("at a wall: a ball that only touches it does not count as holding on", not held_by_touch and stands >= 0.0,
		"held %s, found a place %s" % [held_by_touch, stands >= 0.0])
	_t.check("at a wall: only touching it, the long gap", absf(stands - float(row.slow_gap)) < 0.03, "%.2f s" % stands)
	_t.check("at a wall: holding on, the short gap", absf(holds - float(row.gap)) < 0.03, "%.2f s" % holds)
	game.free()


# How far apart two blows booked now land.
func _apart(units: Array[Node3D]) -> float:
	for unit in units.slice(0, 2):
		LandingBook.reserve(unit, LEAD)
	var out := absf(float(LandingBook.entry_of(units[1]).tick) - float(LandingBook.entry_of(units[0]).tick))
	for unit in units.slice(0, 2):
		LandingBook.cancel(unit)
	return LandingBook.seconds(out)
