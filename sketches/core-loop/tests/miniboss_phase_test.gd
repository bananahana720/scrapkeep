extends SceneTree

const Game := preload("res://src/game.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("miniboss_phase_test")
var game
var phases := []
var cues := []


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	game.ctx.calm = true
	game.events.fight_phase_changed.connect(func(id, phase, count): phases.append([id, phase, count]))
	game.events.attack_cued.connect(func(id, attack, seconds): cues.append([id, attack, seconds]))
	var boss = game.ctx.spawner.spawn_enemy("miniboss", Vector3(0, 40, 0))
	boss.set_physics_process(false)
	boss.live = func(): return true
	boss._begin_attack(Vector3(0, 0, -10))
	boss._land_slam()
	_t.check("in phase 1 the slam vents, with no cue", boss.state == Miniboss.State.WEAK and cues.is_empty())
	boss._enter(Miniboss.State.STALK)
	_t.check("outside the turn hits land and a crush is allowed", not boss.absorbs_hit({}) and boss.crushable())
	_t.check("starts in phase 1 on the phase 1 wind-ups", boss.phase == 1 and is_equal_approx(boss.slam_crouch, Miniboss.SLAM_CROUCH)
		and is_equal_approx(boss.charge_brace, Miniboss.CHARGE_BRACE))
	boss.take_damage(boss.hp - boss.max_hp * 0.55)
	_t.check("above half health it stays in phase 1", boss.phase == 1 and phases.is_empty())
	boss._begin_attack(Vector3(0, 0, -10))
	_t.check("a slam is committed before the turn", boss.telegraph() != null)
	boss.take_damage(boss.hp - boss.max_hp * 0.45)
	_t.check("under half health it turns to phase 2, its committed slam dropped",
		boss.phase == 2 and boss.state == Miniboss.State.TURN and boss.telegraph() == null)
	_t.check("the turn publishes fight_phase_changed %s" % [phases], phases == [["miniboss", 2, FightPhases.MINI_MAX]])
	_t.check("a hit in the turn is absorbed (no damage number) and never a crush", boss.absorbs_hit({}) and not boss.crushable())
	var turning: float = boss.hp
	_t.check("it takes no damage while it turns", boss.take_damage(50.0) == 0.0 and boss.hp == turning)
	boss._physics_process(FightPhases.TRANSITION_SECONDS * 0.5)
	_t.check("still turning halfway through, nothing committed", boss.state == Miniboss.State.TURN and boss.telegraph() == null)
	boss._physics_process(FightPhases.TRANSITION_SECONDS * 0.5 + 0.001)
	_t.check("stalks after the %.1f s turn" % FightPhases.TRANSITION_SECONDS, boss.state == Miniboss.State.STALK)
	_t.check("phase 2 wind-ups: crouch %.3f s, brace %.3f s" % [boss.slam_crouch, boss.charge_brace],
		is_equal_approx(boss.slam_crouch, Miniboss.SLAM_CROUCH * Miniboss.PHASE_TWO_WIND)
		and is_equal_approx(boss.charge_brace, Miniboss.CHARGE_BRACE * Miniboss.PHASE_TWO_WIND))
	var slam_row := float(WindupRows.row("miniboss", boss, "E03").get("lead_seconds", 0.0))
	_t.check("the slam's wind-up row reads the phase 2 lead %.3f s" % slam_row,
		is_equal_approx(slam_row, boss.slam_crouch + Miniboss.SLAM_LEAP) and slam_row >= ChallengeDials.TELL_FLOOR)
	boss._next_attack = 0
	boss._begin_attack(Vector3(0, 0, -10))
	_t.check("phase 2 slam committed", boss.state == Miniboss.State.SLAM_CROUCH and boss.telegraph() != null)
	var windows: int = boss.weak_windows
	boss._land_slam()
	_t.check("the slam is followed by a cue beat with no weak window and nothing committed",
		boss.state == Miniboss.State.CUE and boss.telegraph() == null and boss.weak_windows == windows)
	_t.check("the cue sounds attack_cued for the charge %s" % [cues], cues == [["miniboss", "E04", FightPhases.CUED_TOTAL]])
	boss._physics_process(FightPhases.CUE_LEAD * 0.5)
	_t.check("nothing is drawn during the cue", boss.state == Miniboss.State.CUE and boss.telegraph() == null)
	boss._physics_process(FightPhases.CUE_LEAD * 0.5 + 0.001)
	_t.check("the cue ends in a committed charge lane", boss.state == Miniboss.State.CHARGE_BRACE and boss.telegraph() != null)
	var brace := float(WindupRows.row("miniboss", boss, "E04").get("lead_seconds", 0.0))
	_t.check("the cued charge's drawn tell is %.2f s, cue to hit %.2f s" % [brace, FightPhases.CUE_LEAD + brace],
		is_equal_approx(brace, FightPhases.CUED_WARN) and brace >= ChallengeDials.TELL_FLOOR)
	boss._open_weak_window()
	_t.check("the charge still vents", boss.state == Miniboss.State.WEAK and boss.weak_windows == windows + 1)
	_t.check("an uncued charge braces at the phase 2 wind-up again", is_equal_approx(boss.charge_brace, Miniboss.CHARGE_BRACE * Miniboss.PHASE_TWO_WIND))
	var other = game.ctx.spawner.spawn_enemy("miniboss", Vector3(30, 40, 0))
	other.set_physics_process(false)
	other.live = func(): return true
	other._begin_attack(Vector3(0, 0, -10))
	other._enter(Miniboss.State.SLAM_LEAP)
	other.take_damage(other.hp - other.max_hp * 0.45)
	_t.check("a turn mid-leap drops the slam", other.state == Miniboss.State.TURN and other.telegraph() == null)
	other._physics_process(FightPhases.TRANSITION_SECONDS + 0.001)
	other._begin_attack(Vector3(0, 0, -10))
	_t.check("after a turn that cut the slam, the next charge is uncued and braces %.2f s" % other.charge_brace,
		other.state == Miniboss.State.CHARGE_BRACE and is_equal_approx(other.charge_brace, Miniboss.CHARGE_BRACE * Miniboss.PHASE_TWO_WIND))
	other._clear_telegraph()
	other.free()
	boss.enter_phase(1)
	boss.take_damage(1.0)
	_t.check("it never turns twice or drops back a phase (one turn each for the two)", boss.phase == 2 and phases.size() == 2)
	for name in Miniboss.POSES:
		_t.check("pose row %s has every field" % name, Miniboss.POSES[name].keys() == Miniboss.POSES.stalk.keys())
	for st in [Miniboss.State.TURN, Miniboss.State.CUE]:
		boss.state = st
		boss._clock = 0.2
		boss._pose(0.016)
		_t.check("%s poses from its row" % boss.state_name(), Miniboss.POSES.has(boss.state_name()))
	boss._clear_telegraph()
	boss.free()
	game.free()
	quit(_t.verdict())
