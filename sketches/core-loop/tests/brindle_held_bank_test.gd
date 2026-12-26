extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")

const DT := 1.0 / 90.0
const RAM_FORCE := 150.0

var _game
var _boss
var _combat
var _plate
var _failures := 0
var _phases: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _above() -> void:
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)


func _hit(target, kind: String, force: float) -> void:
	_above()
	_combat.strike(target, kind, force)
	await physics_frame


func _advance(seconds: float) -> void:
	for _i in int(ceil(seconds / DT)):
		_above()
		_boss.advance(DT)


func _stagger_by_rams(hull) -> int:
	var rams := 0
	while not _boss.staggered() and rams < 8:
		await _hit(hull, "ram", RAM_FORCE)
		rams += 1
	return rams


# Two openings can scratch him. The machine still has to finish the phase.
func _break_chunk(hull) -> void:
	await _stagger_by_rams(hull)
	await _hit(hull, "ram", RAM_FORCE)
	_advance(BossPosture.STAGGER_SECONDS + 0.1)
	await _stagger_by_rams(hull)
	var phase: int = _boss.phase
	await _hit(hull, "ram", RAM_FORCE)
	_report("hull cannot take the machine's chunk", phase == _boss.phase, str(_boss.phase))
	for i in _boss.works.QUOTAS[phase] - _boss.works.hits:
		_boss.works.score(_boss.phase, _boss.ship.global_position)
	_boss.advance(DT)
	await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_combat = _game.combat
	_game.ctx.spawner = _combat
	_boss = _game.boss
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.events.boss_phase_changed.connect(func(p: int, _name: String): _phases.append(p))
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	_plate = _game.hud.boss_plate
	var hull = _boss.ship.hull
	_advance(FightPhases.TRANSITION_SECONDS + 0.05)

	var fresh_rams: int = await _stagger_by_rams(hull)
	_advance(BossPosture.STAGGER_SECONDS + 0.1)
	_report("an open phase does not bank", not _boss.banking() and not _plate.banking() and _plate.bank_cap() == 0.0
			and _plate.bar_color() != BossPlate.phase_color(),
		"phase 1 before its chunk breaks: banking %s, plate banking %s, %d rams filled an empty bar" % [_boss.banking(), _plate.banking(), fresh_rams])

	for next in [2, 3, 4]:
		await _break_chunk(hull)
		_report("chunk starts phase %d immediately" % next, _boss.phase == next and _boss.chunks_left() == 5 - next
				and not _boss.banking() and not _plate.banking() and _boss.posture() == 0.0, str(_phases))
		if next < 4:
			var delay: float = _boss._posture.drain_delay
			_boss._posture.drain_delay = FightPhases.TRANSITION_SECONDS * 0.1
			var in_beat: bool = _boss._in_transition()
			await _hit(hull, "ram", RAM_FORCE)
			_advance(FightPhases.TRANSITION_SECONDS * 0.5)
			var late_beat: bool = _boss._in_transition()
			_report("the transition does not bank hits", in_beat and late_beat and _boss.posture() == 0.0,
					"posture %.1f after delay %.1f" % [_boss.posture(), _boss._posture.drain_delay])
			_boss._posture.drain_delay = delay
			_advance(FightPhases.TRANSITION_SECONDS * 0.5 + 0.05)
			await _hit(hull, "ram", RAM_FORCE)
			var opened: float = _boss.posture()
			_advance(BossPosture.DRAIN_DELAY + 1.0)
			# In the third phase only his own crash opens him, so no blow builds the bar there.
			_report("the new bar builds and drains" if next < 3 else "no blow builds the bar of the third phase",
					not _boss._in_transition() and (opened > _boss.posture() if next < 3 else opened == 0.0),
					"%.1f to %.1f" % [opened, _boss.posture()])
	_report("one phase change per break", _phases == [1, 2, 3, 4], str(_phases))

	print("brindle_held_bank_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)
