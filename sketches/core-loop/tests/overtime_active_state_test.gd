extends SceneTree

# Regression and planted-fault guard for Game.overtime_active() vs Overtime's real states
# (src/world/overtime.gd). Overtime.state is only "", "offered", or "spent" (never "live" or
# "flooding"); flood progress lives on Overtime.sluice ("warning" / "flooding") and live waves
# live in Overtime.crew_alive(). After cashing the pot (state == "spent"), the sluice can still
# be warning/flooding (actively carrying the ball and soaking enemies) and overtime crew can still
# be fighting in the yard, so Game.overtime_active() must remain true until all three clear.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Overtime := preload("res://src/world/overtime.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("overtime_active_state_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.player.tuning.apply_args(PackedStringArray(["--overtime=on"]))
	game.flow.press_start()
	game.flow.choose_class(0)
	for _i in 8:
		await physics_frame
	game.ctx.calm = true

	var ot: Overtime = game.flow.gate.overtime
	_t.check("before yard win: overtime_active is false", not game.overtime_active(),
		"state=%s sluice=%s" % [ot.state, ot.sluice])

	await _win_yard(game)
	_t.eq("won yard enters offered state", ot.state, "offered")
	_t.check("offered overtime reports active", game.overtime_active(),
		"state=%s sluice=%s" % [ot.state, ot.sluice])

	_t.check("ringing bell lands overtime crew", ot.ring() and not ot.crew_alive().is_empty())
	_t.check("active after bell ring", game.overtime_active())

	_t.check("sluice opens into warning", ot.open_sluice() and ot.sluice == "warning")
	_t.check("active during sluice warning", game.overtime_active())

	await _sim(Overtime.SLUICE_WARN_S + 0.2)
	_t.eq("sluice transitions to flooding", ot.sluice, "flooding")
	_t.check("active during flooding before cash", game.overtime_active())

	# Mismatch 1: player cashes pot while the flood is still running and crew are alive. Only a fallen elite fills it.
	for enemy: EnemyBase in ot.crew_alive().filter(func(e: EnemyBase) -> bool: return e.kind == Overtime.ELITE_KIND):
		var _hit := enemy.take_damage(1e9)
	_t.check("cashing pot sets state to spent", ot.cash() and ot.state == "spent")
	_t.eq("flood is still running after cash", ot.sluice, "flooding")
	_t.eq("water sheet still shows flooding", ot.water_shown(), "flooding")
	_t.check("overtime crew still alive after cash", not ot.crew_alive().is_empty())
	_t.check("overtime_active stays true while flooding after cash", game.overtime_active(),
		"state=%s sluice=%s crew=%d" % [ot.state, ot.sluice, ot.crew_alive().size()])

	# Mismatch 2: flood finishes, but overtime crew are still fighting in the yard.
	await _sim(Overtime.FLOOD_S[1] + 0.3)
	_t.eq("flood finishes to spent", ot.sluice, "spent")
	_t.check("crew still standing after flood ends", not ot.crew_alive().is_empty())
	_t.check("overtime_active stays true while overtime crew remain alive", game.overtime_active(),
		"state=%s sluice=%s crew=%d" % [ot.state, ot.sluice, ot.crew_alive().size()])

	# Clear remaining crew: now spent + dry + empty -> inactive.
	await _clear_crew(game, ot)
	_t.eq("crew cleared", ot.crew_alive().size(), 0)
	_t.check("overtime_active turns false once pot spent, flood dry, and crew cleared", not game.overtime_active(),
		"state=%s sluice=%s crew=%d" % [ot.state, ot.sluice, ot.crew_alive().size()])

	# Mismatch 3: cash pot first with sluice still ready, then open sluice later while state == "spent".
	ot.offer(ot.centre, 0.0, LockRows.row("park_dam")["lock"])
	_t.check("re-offered yard is active", game.overtime_active())
	_t.check("ring then clear crew then cash", ot.ring())
	await _clear_crew(game, ot)
	_t.check("cash with sluice still ready", ot.cash() and ot.state == "spent" and ot.sluice == "ready")
	_t.check("inactive when spent, crew dead, and sluice unopened", not game.overtime_active())
	_t.check("sluice can still open after cash", ot.open_sluice() and ot.sluice == "warning")
	_t.check("overtime_active turns true during post-cash sluice warning", game.overtime_active(),
		"state=%s sluice=%s" % [ot.state, ot.sluice])
	await _sim(Overtime.SLUICE_WARN_S + 0.2)
	_t.eq("post-cash sluice enters flooding", ot.sluice, "flooding")
	_t.check("overtime_active stays true during post-cash flood", game.overtime_active(),
		"state=%s sluice=%s" % [ot.state, ot.sluice])
	await _sim(Overtime.FLOOD_S[1] + 0.3)
	_t.eq("post-cash flood drains to spent", ot.sluice, "spent")
	_t.check("overtime_active returns false after post-cash flood drains", not game.overtime_active())

	ot.clear()
	_t.check("overtime_active is false after clear", not game.overtime_active())

	game.queue_free()
	await process_frame
	quit(_t.verdict())


func _clear_crew(game, ot) -> void:
	for _round in 8:
		var alive: Array = ot.crew_alive()
		if alive.is_empty():
			return
		for enemy in alive:
			game.ctx.spawner.strike(enemy, "ram", 1000000.0)
		await physics_frame


func _sim(seconds: float) -> void:
	for _i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _win_yard(game) -> void:
	var locks = game.flow.gate
	var row: Dictionary = LockRows.row("park_dam")["lock"]
	var beacon: Vector3 = game.flow.beacon.global_position
	var spot := beacon + Vector3(0.0, 0.0, -float(row["within_m"]) + 50.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.0), Vector3.ZERO)
	game.player.source.hold = {"brake_held": true}
	var ticks := 0
	while locks.lock_state != "spent" and ticks < 60 * Engine.physics_ticks_per_second:
		for enemy in locks.crew_alive():
			game.ctx.spawner.strike(enemy, "ram", 1000000.0)
		await physics_frame
		ticks += 1
	game.player.source.hold = {}
	_t.check("dam yard won for real", locks.lock_state == "spent" and locks.lock_won)
