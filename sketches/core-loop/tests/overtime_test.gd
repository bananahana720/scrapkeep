extends SceneTree

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Overtime := preload("res://src/world/overtime.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const T := preload("res://tests/support/t.gd")

# Reservoir on the dam yard (src/world/overtime.gd, docs/design/loops.md Spec 2), on the real
# park_dam: the flag is explicitly disabled and a won yard then offers nothing; with --overtime=on a won
# yard (stage_locks.gd _pay_crew) offers the bell, the pot and the sluice; each ring lands the row's
# last wave plus a plated brute as yard crew, three at most; a ram at speed rings the bell and a
# slow touch does not; the pot pays by fallen elites and ends the overtime; the sluice warns, floods for its
# rung length, soaks the machines (wet armour) and carries the ball along the flow; an arc hit on a
# soaked machine jumps once to the soaked machines near it; leaving the stage clears it all.
# Evidence limit: the rules and the wiring, not a played yard; whether the gamble pulls a player
# back is the sitting's question.

var _t := T.new("overtime_test")
var _facts: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	_rows()
	await _off()
	await _on()
	await _rolled_past()
	quit(_t.verdict())


func _game(flags: PackedStringArray):
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.player.tuning.apply_args(flags)
	_facts = []
	game.events.world_fact.connect(func(kind: String, at: Vector3): _facts.append(kind))
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 8:
		await physics_frame
	game.ctx.calm = true
	return game


func _sim(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _count(kind: String) -> int:
	return _facts.count(kind)


func _rows() -> void:
	for kind in ["overtime_offered", "overtime_rung", "overtime_filled", "overtime_spilled", "overtime_paid", "sluice_warning", "sluice_open"]:
		_t.check("%s has a WORLD_ROWS row" % kind, not EventKinds.world_row(kind).is_empty())
	_t.check("the dam's lock names a flow", (LockRows.row("park_dam")["lock"]["overtime"]["flow"] as Array).size() == 3)


# Stop on the apron below the incline and clear each wave as it lands.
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
	_t.check("the yard is won for real", locks.lock_state == "spent" and locks.lock_won, "%s after %d ticks" % [locks.lock_state, ticks])


func _off() -> void:
	var game = await _game(PackedStringArray(["--overtime=off"]))
	_t.eq("flag explicitly disabled", game.player.tuning.option("overtime"), "off")
	await _win_yard(game)
	_t.eq("a won yard offers nothing with the flag off", game.flow.gate.overtime.state, "")
	_t.eq("and says nothing", _count("overtime_offered"), 0)
	game.queue_free()
	await process_frame


# In a game of its own, after the other: where the ball has been decides where the next ring's crew lands.
func _rolled_past() -> void:
	var game: Node3D = await _game(PackedStringArray(["--overtime=on"]))
	var ot: Overtime = game.flow.gate.overtime
	await _win_yard(game)
	var at: Vector3 = ot.prop_at("bell")
	var ball: PlayerBall = game.player
	ball.reset_to(at + Vector3.UP * 15.0, Vector3.ZERO)
	await _sim(0.1)
	var _near: bool = _t.eq("a ball at the bell has not rolled past", _count("bell_passed"), 0)
	for visit: int in 2:
		ball.reset_to(at + Vector3(Overtime.PASS_FAR_M + 5.0, 80.0, 0.0), Vector3.ZERO)
		await _sim(0.1)
	var _passed: bool = _t.eq("one that leaves it unrung has, once", _count("bell_passed"), 1)
	game.queue_free()
	await process_frame


func _on() -> void:
	var game = await _game(PackedStringArray(["--overtime=on"]))
	var ot: Overtime = game.flow.gate.overtime
	await _win_yard(game)
	_t.eq("a won yard offers overtime", ot.state, "offered")
	_t.eq("the offer is heard", _count("overtime_offered"), 1)
	_t.check("the bell, the pot and the sluice stand",
		[ot.prop_at("bell"), ot.prop_at("pot"), ot.prop_at("sluice")].all(func(p: Vector3): return p != Vector3.INF))
	_t.check("an empty pot has nothing to cash", not ot.cash() and ot.state == "offered")

	# A slow touch does not ring the bell; a ram at speed does.
	var at: Vector3 = ot.prop_at("bell")
	game.player.reset_to(at + Vector3.UP * 0.5, Vector3(2.0, 0.0, 0.0))
	await _sim(0.1)
	_t.eq("a slow touch leaves the bell alone", ot.rings, 0)
	var speed: float = game.player.tuning.tier_cruise() * 1.3
	game.player.reset_to(at + Vector3(-1.0, 0.5, 0.0), Vector3(speed, 0.0, 0.0))
	await _sim(0.1)
	_t.eq("a ram rings it", ot.rings, 1)
	var _told: bool = _t.eq("and the lines hear of it", _count("bell_rung"), 1)
	var last: Array = LockRows.row("park_dam")["lock"]["waves"].back()
	var crew: Array = ot.crew_alive()
	_t.eq("one ring lands the last wave and a brute", crew.size(), last.size() + 1)
	var marks = ot.get_node_or_null("ArenaWaveMarks")
	_t.check("the whistle's cross shows with the crew, one per member, held off the floor",
		marks != null and marks.get_child_count() == crew.size() and marks.get_children().all(func(m: MeshInstance3D):
			return m.global_position.y - game.ctx.terrain.height(m.global_position.x, m.global_position.z) >= 1.5))
	_t.check("the overtime crew is yard crew", crew.all(func(e): return e.has_meta("yard_crew")))
	_t.eq("a brute among them", crew.filter(func(e: EnemyBase) -> bool: return e.kind == Overtime.ELITE_KIND).size(), 1)
	# From here a hit would spill the pot, which overtime_spill_test checks.
	game.ctx.run.consumable_grace_left = 1000.0
	var first := crew.size()
	var _rang := ot.ring() and ot.ring()
	_t.eq("All three overlapping waves remain in the fight", ot.crew_alive().size(), 3 * first)
	_t.check("three rings at most", not ot.ring() and ot.rings == Overtime.MAX_RINGS, "rings %d" % ot.rings)
	_t.eq("each ring is heard", _count("overtime_rung"), 3)
	_t.eq("the ground shows a ring for each", _ground_rings(game), Overtime.MAX_RINGS)
	var _empty := _t.check("three rings alone fill nothing", ot.filled == 0 and not ot.cash() and ot.state == "offered", "filled %d" % ot.filled)

	var parts: int = game.ctx.run.parts.size()
	var cores: int = game.ctx.run.bonus_cores

	# The sluice: warning, then a flood as long as the third rung, soaking the yard.
	game.player.reset_to(ot.centre + Vector3.UP * 0.5, Vector3.ZERO)
	_t.check("the sluice opens", ot.open_sluice() and ot.sluice == "warning")
	_t.check("one sluice a yard", not ot.open_sluice())
	_t.eq("the warning shows the sheet's circle", ot.water_shown(), "warning")
	await _sim(Overtime.SLUICE_WARN_S - 0.2)
	_t.eq("it whistles first", ot.sluice, "warning")
	await _sim(0.4)
	_t.eq("then it runs", ot.sluice, "flooding")
	_t.near("for the third rung's length", ot.flood_left, Overtime.FLOOD_S[3], 0.3)
	_t.eq("the sheet shows full", ot.water_shown(), "flooding")
	await _sim(0.6)
	var soaked: Array = ot.crew_alive().filter(func(e): return e.wet())
	_t.eq("the crew is soaked", soaked.size(), ot.crew_alive().size())
	var lobbers: Array = soaked.filter(func(e): return e.kind == "lobber")
	_t.check("a soaked lobber reads wet", not lobbers.is_empty() and lobbers[0].armour_class() == "wet")
	var carried := await _along(game, ot)

	# Arc on a soaked machine jumps once to the soaked machines near it. Pick two the crew still
	# has: the harder crew can lose a member to the ball while it rolls along the flow.
	var standing: Array = soaked.filter(func(e): return is_instance_valid(e) and not e.is_dead())
	_t.check("two soaked machines still stand", standing.size() >= 2, "%d standing" % standing.size())
	if standing.size() < 2:
		game.queue_free()
		await process_frame
		return
	var a = standing[0]
	var b = standing[1]
	for e in [a, b]:
		e.live = Callable(self, "_never")
		e.hp = 100000.0
		e.max_hp = 100000.0
		e.plating = 0.0
	b.global_position = a.global_position + Vector3(3.0, 0.0, 0.0)
	var b_before: float = b.hp
	game.ctx.spawner.strike(a, "arc", 20.0)
	_t.check("arc jumps to a soaked neighbour", b.hp < b_before, "neighbour lost %.1f" % (b_before - b.hp))

	# The pot pays by fallen elites and ends the overtime.
	for e: EnemyBase in ot.crew_alive().filter(func(e: EnemyBase) -> bool: return e.kind == Overtime.ELITE_KIND):
		var _hit := e.take_damage(1e9)
	var _filled := _t.eq("every fallen elite fills the pot", [ot.filled, _count("overtime_filled")], [3, 3])
	_t.check("the pot pays, once", ot.cash() and not ot.cash() and ot.state == "spent" and _count("overtime_paid") == 1,
		"state %s, paid %d times" % [ot.state, _count("overtime_paid")])
	var hoops: Array = game.find_children("OvertimeHoop*", "MeshInstance3D", true, false)
	_t.eq("a paid pot takes its hoops along", hoops.map(func(hoop: MeshInstance3D) -> bool: return hoop.is_visible_in_tree()), [false, false, false])
	_t.eq("and its rings on the ground", _ground_rings(game), 0)
	_t.eq("three elites pay two rare parts", game.ctx.run.parts.size() - parts, 2)
	_t.eq("and a core", game.ctx.run.bonus_cores - cores, 1)
	_t.check("no ring after the pot", not ot.ring())

	await _sim(Overtime.FLOOD_S[3])
	_t.eq("the flood runs dry", ot.sluice, "spent")
	var rolled := await _along(game, ot)
	_t.check("the sheet carries the ball down the flow", carried > rolled + 1.0,
		"from rest, 0.25 s: %.1f m/s along in the flood, %.1f dry" % [carried, rolled])
	var still: Array = soaked.filter(func(e): return is_instance_valid(e) and not e.is_dead())
	ot.clear()
	await _sim(Overtime.WET_S)
	_t.check("soaked machines dry on their own once the yard is gone", not still.is_empty()
			and still.all(func(e): return not is_instance_valid(e) or not e.wet()), "%d machines" % still.size())
	ot.offer(ot.centre, 0.0, LockRows.row("park_dam")["lock"])
	game.events.flow_changed.emit("gates")
	_t.check("leaving clears it", ot.state == "" and ot.prop_at("bell") == Vector3.INF and ot.water_shown() == "")
	game.queue_free()
	await process_frame


# Along-flow speed a ball dropped at rest in the yard's centre has after a quarter second.
func _along(game, ot) -> float:
	game.player.reset_to(ot.centre + Vector3.UP * 0.5, Vector3.ZERO)
	await _sim(0.25)
	return game.player.planar_velocity().dot(ot.flow_dir)


func _ground_rings(game) -> int:
	return game.find_children("OvertimeRing*", "MeshInstance3D", true, false) \
		.filter(func(mesh): return mesh.is_visible_in_tree()).size()


func _never() -> bool:
	return false
