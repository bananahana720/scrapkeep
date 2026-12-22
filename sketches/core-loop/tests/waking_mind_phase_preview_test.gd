extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const T := preload("res://tests/support/t.gd")

# FX-24: Waking and Mind share FightPhases phase transitions. The Mind shows its next phase with the room itself and
# marks nothing in the beat, and neither does the Waking: a ring of boxes that means nothing yet only teaches the
# player to read past the marks that do. No mark, no telegraph event, no damage while the ball falls.

const DT := 1.0 / 90.0

var _t := T.new("waking_mind_phase_preview_test")
var _game
var _telegraphs: Array = []


func _initialize() -> void:
	ChallengeDials.reset()
	_framework()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _framework() -> void:
	_t.check("FX-24: ChallengeDials defines waking and mind transition_mult",
		ChallengeDials.DEFAULTS.has("waking.transition_mult") and ChallengeDials.DEFAULTS.has("mind.transition_mult"))
	for id in ["waking", "mind"]:
		_t.check("FX-24: %s shows its next floor itself and lays no preview mark" % id,
			[2, 3, 4].all(func(p): return FightPhases.preview_row(id, p).is_empty()))


func _advance_boss(boss, seconds: float, ball: Vector3) -> void:
	for _i in int(ceil(seconds / DT)):
		_game.player.reset_to(ball, Vector3.ZERO)
		boss._physics_process(DT)


func _check_rescue(boss, world: int) -> void:
	var player = _game.player
	var original: Callable = player.set_piece_phase
	var edge: Vector3 = boss.pad.global_position + Vector3.RIGHT * 180.0
	var probes := [edge]
	if world == 2:
		probes.append(boss.pad.global_position + Vector3.DOWN * 15.0)
	for point in probes:
		player.set_piece_phase = func(): return "flight"
		_advance_boss(boss, DT, point)
		_t.check("world %d leaves a scripted flight alone" % world, player.ball_position().is_equal_approx(point))
		player.set_piece_phase = original
		_advance_boss(boss, DT, point)
		_t.check("world %d handles a stray ball after landing" % world, player.shown_position().is_equal_approx(point) == (world == 2))
	player.reset_to(boss.rescue_point())


func _waking_beats() -> void:
	Harness.enter_world(_game, 2)
	var boss = Harness.module(_game, 2)
	await physics_frame
	_check_rescue(boss, 2)
	for next in [2, 3]:
		_telegraphs.clear()
		var hp_before: float = _game.run.hp
		boss.jump_to_phase(next)
		_advance_boss(boss, FightPhases.TRANSITION_SECONDS - 0.1, boss.rescue_point())
		var marks: Array = _game.find_children("*", "", true, false).filter(func(n): return n is Hazard)
		_t.check("waking floor %d opens without a mark, an attack or damage" % next,
			marks.is_empty() and _telegraphs.is_empty() and _game.run.hp == hp_before,
			"marks=%s telegraphs=%s hp=%.1f->%.1f" % [marks, _telegraphs, hp_before, _game.run.hp])
	boss.exit_arena()
	await physics_frame


func _mind_beats() -> void:
	Harness.enter_world(_game, 3)
	var boss = Harness.module(_game, 3)
	await physics_frame
	_check_rescue(boss, 3)
	for next in [2, 3, 4]:
		_telegraphs.clear()
		var hp_before: float = _game.run.hp
		boss.jump_to_phase(next)
		_advance_boss(boss, FightPhases.TRANSITION_SECONDS - 0.1, boss.rescue_point())
		_t.check("mind phase %d beat shows no mark, commits no attacks and deals zero damage" % next,
			boss.attacks.is_empty() and _telegraphs.is_empty() and _game.run.hp == hp_before,
			"telegraphs=%s hp=%.1f->%.1f" % [_telegraphs, hp_before, _game.run.hp])
		_advance_boss(boss, 0.25, boss.rescue_point())
	boss.exit_arena()
	await physics_frame


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.ctx.events.boss_attack_telegraphed.connect(func(id: String, _s: float): _telegraphs.append(id))
	Harness.boot(_game)
	_game.run.max_hp = 100000.0
	_game.run.hp = 100000.0
	await _waking_beats()
	await _mind_beats()
	ChallengeDials.reset()
	_game.free()
	quit(_t.verdict())
