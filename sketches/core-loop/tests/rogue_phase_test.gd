extends SceneTree

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("rogue_phase_test")
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	game.ctx.calm = true
	for kind in Rogue.ROWS:
		var rogue = game.ctx.spawner.spawn_enemy(kind, Vector3(0, 40, 0))
		rogue.set_physics_process(false)
		var row: Dictionary = Rogue.ROWS[kind]
		var first := String(row.attacks[0])
		var second := String(row.attacks[1])
		var lane_before: float = rogue.wind_lane
		rogue._begin_attack(Vector3(0, 0, -10))
		var committed: float = rogue._seconds("wind")
		rogue.enter_phase(2)
		_t.check(kind + " a committed wind-up keeps its length into phase 2", is_equal_approx(rogue._seconds("wind"), committed))
		rogue._clear_telegraph()
		rogue.phase = 1
		rogue._set_leads()
		rogue._next = 0
		_t.check(kind + " starts in phase 1 on its anthem", rogue.phase == 1 and rogue.anthem() == row.anthem)
		rogue._begin_attack(Vector3(0, 0, -10))
		rogue.take_damage(rogue.hp - rogue.max_hp * 0.4)
		_t.check(kind + " under half health enters phase 2, anthem " + rogue.anthem(), rogue.phase == 2 and rogue.anthem() == row.anthem_heavy)
		_t.check(kind + " turns, with its committed attack dropped", rogue.state == Rogue.State.TURN and rogue.telegraph() == null)
		var hp_turning: float = rogue.hp
		_t.check(kind + " takes no damage while it turns", rogue.take_damage(50.0) == 0.0 and rogue.hp == hp_turning)
		rogue.live = func(): return true
		rogue._physics_process(Rogue.TURN_SECONDS * 0.5)
		_t.check(kind + " still turning halfway through", rogue.state == Rogue.State.TURN)
		rogue._physics_process(Rogue.TURN_SECONDS * 0.5 + 0.001)
		_t.check(kind + " stalks after the turn", rogue.state == Rogue.State.STALK)
		rogue._enter(Rogue.State.STALK)
		rogue._next = 0
		_t.check(kind + " lane wind-up shortened", is_equal_approx(rogue.wind_lane, lane_before * Rogue.PHASE_TWO_WIND))
		rogue._begin_attack(Vector3(0, 0, -10))
		_t.check(kind + " %s winds up in %.2f s" % [first, rogue._seconds("wind")],
			rogue.attack == first and is_equal_approx(rogue._seconds("wind"), float(Rogue.ATTACKS[first].wind) * rogue.beat() * Rogue.PHASE_TWO_WIND))
		var lane_row := ""
		for id in WindupRows.ROWS[kind].attacks:
			if WindupRows.ROWS[kind].attacks[id] == ["wind_lane"]:
				lane_row = id
		_t.check(kind + " wind-up row reads the phase 2 lead", is_equal_approx(WindupRows.row(kind, rogue, lane_row).get("lead_seconds", 0.0), rogue.wind_lane))
		rogue.state = Rogue.State.STRIKE
		rogue._finish_strike()
		_t.check(kind + " %s is followed by a cue beat that commits nothing" % first, rogue.state == Rogue.State.CUE and rogue.telegraph() == null)
		rogue._begin_attack(Vector3(0, 0, -10))
		_t.check(kind + " %s chains into %s with no vented window" % [first, second],
			rogue.state == Rogue.State.WIND and rogue.attack == second and rogue.telegraph() != null)
		_t.check(kind + " phase 2 wind-up stays over the tell floor", rogue._seconds("wind") >= ChallengeDials.TELL_FLOOR)
		rogue.state = Rogue.State.STRIKE
		rogue._finish_strike()
		_t.check(kind + " %s still vents" % second, rogue.state == Rogue.State.WEAK)
		rogue.enter_phase(1)
		_t.check(kind + " never drops back a phase", rogue.phase == 2)
		rogue._clear_telegraph()
		rogue.free()
	game.free()
	quit(_t.verdict())
