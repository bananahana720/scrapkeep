extends SceneTree
# Nobody waits him out. A ball that stands still, in the crane phase or in the chase, is asked for a
# hit again and again, always behind the full warning. A ball that keeps rolling is left to its ride,
# and one that drives into him on his run catches him.
# PLANT --plant-truce -> [90 Hz the cranes keep sweeping at a ball that waits]
# PLANT --plant-patient-scooter -> [90 Hz the scooter turns on a ball that waits]
# PLANT --plant-snap-run -> [90 Hz his run shows its lane first]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const ScooterRush := preload("res://src/boss/scooter_rush.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_patience_test")
var _game
var _boss
var _asked: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	_game.events.boss_attack_telegraphed.connect(func(id, warn): _asked.append([String(id), _boss.clock, warn]))
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	for hz in [60, 90, 120]:
		await _cranes(hz)
		await _scooter(hz)
	_who_rams()
	_game.free()
	quit(_t.verdict())


func _still(r: float) -> void:
	Harness.put_ball(_game, _boss.arena.point_at(0.6, r, 1.05))
	_game.player.state.velocity = Vector3.ZERO


func _cranes(hz: int) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	_asked.clear()
	var dt := 1.0 / hz
	for i in roundi(40.0 * hz):
		_still(36.0)
		if hz == 90 and T.plant_active("--plant-truce"):
			for bundle in _boss.works.loads:
				bundle.hooked = true
		_game.run.heal(1000.0)
		_boss.advance(dt)
	var sweeps := _asked.filter(func(a): return a[0] == "crane_sweep")
	var gap := 0.0
	for i in range(1, sweeps.size()):
		gap = maxf(gap, sweeps[i][1] - sweeps[i - 1][1])
	gap = maxf(gap, _boss.clock - sweeps[-1][1]) if not sweeps.is_empty() else INF
	# Sweep and rewind, six quiet seconds, the fall of the load.
	_t.check("%d Hz the cranes keep sweeping at a ball that waits" % hz, sweeps.size() >= 5 and gap <= 11.0,
		"%d sweeps, longest gap %.1f s" % [sweeps.size(), gap])


func _scooter(hz: int) -> void:
	_boss.exit_arena()
	_boss.enter_arena(Vector3.RIGHT * 18.0)
	await physics_frame
	await physics_frame
	_still(20.0)
	# He leaves the wreck where his last charge hit the wall.
	_boss.ship.move_to(_boss.arena.point_at(2.4, Rules.CHARGE_STOP_R), Vector3.RIGHT)
	_boss.jump_to_phase(4)
	var dt := 1.0 / hz
	while not _boss.scooter_landed():
		_still(20.0)
		_boss.advance(dt)
	_asked.clear()
	var landed: float = _boss.clock
	var nearest := INF
	var early := INF
	for i in roundi(26.0 * hz):
		_still(20.0)
		if hz == 90 and T.plant_active("--plant-patient-scooter"):
			_game.player.state.velocity = Vector3.RIGHT * 14.0
		_game.run.heal(1000.0)
		var before: Vector3 = _boss.scooter.global_position
		_boss.advance(dt)
		nearest = minf(nearest, _boss.scooter.global_position.distance_to(_game.player.shown_position()))
		if hz == 90 and T.plant_active("--plant-snap-run") and _boss.rushing():
			for h in _boss.active_hazards():
				if h.attack_id == "charge":
					h.warn_seconds = 0.2
		if _boss.scooter.global_position.distance_to(before) > 28.0 * dt and _boss.rushing():
			early = minf(early, _boss.clock - _lane_at())
	var runs := _asked.filter(func(a): return a[0] == "charge")
	_t.check("%d Hz the scooter turns on a ball that waits" % hz,
		runs.size() >= 2 and runs[0][1] - landed <= 12.0 and nearest < 2.0 and _boss.state == _boss.EJECT,
		"%d runs, first after %.1f s, passed at %.1f m" % [runs.size(), runs[0][1] - landed if not runs.is_empty() else -1.0, nearest])
	_t.check("%d Hz his run shows its lane first" % hz, early >= Rules.CHARGE_WARN - 0.05 and early < INF, "%.2f s" % early)
	var back: float = absf(_boss.arena.radius_of(_boss.scooter.global_position) - Rules.SCOOTER_RING)
	_t.check("%d Hz he stays in the bowl" % hz, back <= Rules.SCOOTER_RING and _boss.arena.radius_of(_boss.scooter.global_position) <= Rules.RUSH_END_R + 0.1)
	while _boss.rushing():
		_still(20.0)
		_boss.advance(dt)
	_asked.clear()
	for i in roundi(12.0 * hz):
		_game.player.state.velocity = Vector3.RIGHT * 14.0
		_game.run.heal(1000.0)
		_boss.advance(dt)
	_t.check("%d Hz a rolling ball is left to its ride" % hz, _asked.filter(func(a): return a[0] == "charge").is_empty())
	_game.player.state.velocity = Vector3.ZERO


func _lane_at() -> float:
	var lanes := _asked.filter(func(a): return a[0] == "charge")
	return lanes[-1][1] if not lanes.is_empty() else -INF


func _who_rams() -> void:
	var ball := Vector3.ZERO
	var at := Vector3(6.0, 1.0, 0.0)
	_t.check("driving into him on his run takes him", ScooterRush.rammed_by(Vector3.RIGHT * 14.0, ball, at))
	_t.check("waiting for him or crossing his lane does not",
		not ScooterRush.rammed_by(Vector3.ZERO, ball, at) and not ScooterRush.rammed_by(Vector3.BACK * 20.0, ball, at))
