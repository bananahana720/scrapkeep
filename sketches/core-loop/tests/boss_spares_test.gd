# guards: src/boss/boss.gd _marked_hit _hold_back _step_crates
# guards: src/boss/waking.gd _cue _hurt
# guards: src/boss/waking_floors.gd _too_soon take_back
extends SceneTree
# After a marked blow of the first or second world's boss has hit, no other blow of that boss lands for three seconds.
# And he does not stop: a ball that stays where it is gets hit again and again, in every phase.
# PLANT --plant-brindle-again -> [Brindle 2: no second blow while the ball is spared]
# PLANT --plant-waking-again -> [Waking 2: no second blow while the ball is spared]
#
# Evidence limit: each boss is stepped by hand and the ball is put back on its spot every tick. On the Waking's
# second floor a plate counts as mended at every hit, and on its third the ball stands where the next blow comes soonest.
# Brindle's run and the Waking's first and last floor kept their distance before the rule too. Left out: a ball that rolls
# or rides the climb, harder shifts, a reeling boss, two blows either side of a phase change, and marks that touch a
# spared ball without counting.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Brindle := preload("res://tests/doubles/boss_harness.gd")
const Module := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const BLOWS := 5
const LONGEST_S := 60.0
# Metres from the middle where more than one thing of his reaches the ball, for each phase.
const BRINDLE_SPOTS := [12.0, 20.0, 48.0, 48.0]
const WAKING_SPOT := Vector3(4.0, 0.0, 14.0)
const HUB := Vector3(-3.0, 0.0, 0.0)

var _dt := 1.0 / Engine.physics_ticks_per_second
var _t := T.new("boss_spares_test")
var _game: Game
var _boss: Node
var _hits: Array[float] = []
var _sources := {}


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Brindle.start_run(_game)
	_game.run.set_max_hp(100000.0)
	_game.events.player_hit.connect(_hit)
	for phase: int in [1, 2, 3, 4]:
		Brindle.enter(_game, Vector3.RIGHT * 18.0)
		_boss = _game.boss
		_boss.set_physics_process(false)
		_boss.jump_to_phase(phase)
		await physics_frame
		_watch("Brindle", phase, _boss.arena.point_at(0.0, BRINDLE_SPOTS[phase - 1], _game.tuning.RADIUS))
	Module.enter_world(_game, 2)
	_boss = Module.module(_game, 2)
	for phase: int in [1, 2, 3, 4]:
		_boss.set_physics_process(true)
		_boss.jump_to_phase(phase)
		# It counts on a ball that has come down to this floor.
		await physics_frame
		_game.player.reset_to(_on_floor(WAKING_SPOT), Vector3.ZERO)
		for i in 90:
			await physics_frame
			if i > 20 and not _boss.falling():
				break
		_boss.set_physics_process(false)
		_watch("Waking", phase, _on_floor(WAKING_SPOT))
	_game.free()
	quit(_t.verdict())


func _hit(_amount: float, source: String) -> void:
	_hits.append(_boss.clock)
	_sources[source] = true
	# He books the hit right after this, and so as one that lies three seconds back.
	if _forgets():
		_boss.clock -= DamageRule.BOSS_SPARES_S


func _watch(who: String, phase: int, spot: Vector3) -> void:
	_hits.clear()
	_sources.clear()
	for i in roundi(LONGEST_S / _dt):
		var before := _hits.size()
		_game.player.reset_to(_before_the_arm() if who == "Waking" and phase == 3 else spot, Vector3.ZERO)
		_game.run.heal(100000.0)
		_game.run.advance(_dt)
		if who == "Brindle":
			_boss.advance(_dt)
		else:
			_boss._physics_process(_dt)
		if _hits.size() > before:
			_forget()
			if who == "Waking" and phase == 2:
				_boss.floors.slab_due = true
		if _hits.size() >= BLOWS or _boss.phase != phase:
			break
	var gaps := []
	for i in range(1, _hits.size()):
		gaps.append(snappedf(_hits[i] - _hits[i - 1], 0.01))
	var seen := "%s %s" % [gaps, _sources.keys()]
	var _a := _t.check("%s %d: a ball that does nothing is hit again and again" % [who, phase], _hits.size() >= 3, seen)
	var _b := _t.check("%s %d: no second blow while the ball is spared" % [who, phase],
		gaps.size() > 0 and gaps.min() >= DamageRule.BOSS_SPARES_S - _dt - 0.005, seen)


func _on_floor(at: Vector3) -> Vector3:
	var spot: Vector3 = _boss.arena_center() + at
	spot.y = _boss.ground_height_at(spot) + _game.tuning.RADIUS
	return spot


# In the middle only a slab comes, under the arm only the arm. First a slab hits and then the arm, then the arm hits while
# a slab is on its way to the middle.
func _before_the_arm() -> Vector3:
	var turn := _hits.size() % 3
	if turn == 1 or (turn == 2 and _boss.floors.debris_left > 0.0):
		return _on_floor(Vector3.BACK.rotated(Vector3.UP, _boss.floors.broom) * 14.0)
	return _on_floor(HUB)


# The planted fault: the boss forgets at once that he has hit.
func _forget() -> void:
	if _forgets():
		_boss.clock += DamageRule.BOSS_SPARES_S
	elif _boss != _game.boss and T.plant_active("--plant-waking-again"):
		_boss.floors.thrown = -INF


func _forgets() -> bool:
	return _boss == _game.boss and T.plant_active("--plant-brindle-again")
