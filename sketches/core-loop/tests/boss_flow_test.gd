extends SceneTree
# guards: src/combat/warden.gd judge_hit

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Arena := preload("res://src/boss/arena.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const FlourishCues := preload("res://src/presentation/flourish_cues.gd")
const FlourishRows := preload("res://src/presentation/flourish_rows.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const T := preload("res://tests/support/t.gd")

# Drive the full stage, arena, scooter chase, victory and retry paths through the run flow.
#
# PLANT --plant-shut-valve -> [quench ride]
# PLANT --plant-soft-hull -> [damage alone breaks no phase]
# PLANT --plant-late-phase -> [hits by his own iron break every phase]
# PLANT --plant-fast-scooter -> [scooter pace]

const DT := 1.0 / 90.0
const DAMAGE_SECONDS := 25.0
# From here on in the chase he is out of breath.
const WINDED_SECONDS := 16.0
const LIMIT := 60.0

# The legacy final-stage rule runs on a three-stage double using surviving maps.
# 2026-10-04: retire with F6 the local plating cases; keep the flow regression.
class LegacyGame extends "res://src/game.gd":
	func _chosen_table():
		return preload("res://tests/doubles/two_world_defs.gd").FirstWorld

var _game
var _double
var _boss
var _failures := 0
var _started := false
var _log: Array = []
var _phases: Array = []
var _states: Array[String] = []
var _slag_hits: Array = []
var _flee_until := -1.0


func _initialize() -> void:
	_game = LegacyGame.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _started:
		return false
	_started = true
	_double = Harness.install(_game)
	_boss = _game.boss
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var events = _game.events
	events.boss_arena_entered.connect(func(): _log.append("arena_entered"))
	events.boss_phase_changed.connect(_on_phase)
	events.boss_defeated.connect(func(): _log.append("defeated@%.2f" % _boss.clock))
	events.flow_changed.connect(func(s: String): _states.append(s))
	events.player_hit.connect(_on_hit)
	_run_all()
	return false


# The fight to the end waits physics frames (the posture rule keys a contact to its
# frame), so the checks run as a coroutine and the verdict follows them.
func _run_all() -> void:
	await _run_checks()
	print("boss_flow_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)


func _on_phase(phase: int, phase_name: String) -> void:
	_log.append("phase_%d" % phase)
	var spilled := 0
	for p in _boss.pickups_left():
		spilled += p["value"]
	_phases.append({"phase": phase, "name": phase_name, "clock": _boss.clock, "live_phase": _boss.phase, "phase_clock": _boss.phase_clock, "spilled": spilled})


func _on_hit(amount: float, source: String) -> void:
	if source != "brindle_slag":
		return
	var ball: Vector3 = _game.player.ball_position()
	var inside := false
	for h in _boss.active_hazards():
		if h.attack_id.begins_with("slag") and h.is_live() and h.age >= 1.0 and h.contains(ball):
			inside = true
	_slag_hits.append({"amount": amount, "inside": inside})


func _run_checks() -> void:
	Harness.start_run(_game)
	_run_to_boss()
	var flow = _game.flow
	_report("arena entry", flow.state_name() == "boss" and _log.slice(0, 2) == ["arena_entered", "phase_1"] and _phases[0]["name"] == "Requisition"
			# Re-pinned 2026-10-15 (BRINDLE-SCUTTLE): hull plating 120 to 110 in boss_rules.gd.
			and flow.boss_active and flow.boss_plating == 110.0 and _boss.phase == 1 and _boss.arena != null,
		"stage 3's end entered %s; published %s; boss_active %s, boss_plating %.0f" % [flow.state_name(), str(_log), flow.boss_active, flow.boss_plating])
	var kept: Vector3 = _game.run.snapshot_value("entry_position")
	var placed: Vector3 = _boss.arena.entry_point()
	_report("entry pose recorded", kept.distance_to(placed) < 0.01 and _game.player.ball_position().distance_to(placed) < 0.01,
		"flow's arena-entry checkpoint holds %s, the arena's entry point %s (the ball is placed at once, not by a pending teleport)" % [kept, placed])
	var entries: Array = _game.codex.entries(CodexEntries.CATEGORY).filter(func(e): return e["id"].begins_with("brindle_"))
	_report("codex entries", entries.size() == 4 and entries.all(func(e): return e["hint"] != "" and e["clue"] != "" and e["category"] == "enemy"),
		"%d brindle entries declared in the enemy category: %s" % [entries.size(), str(entries.map(func(e): return e["id"]))])

	_clash_checks()
	_quench_checks()
	_death_checks()
	await _fight_to_the_end()


# Stage 3 is entered and its launch flight finished, the way a run reaches the arena.
func _run_to_boss() -> void:
	var flow = _game.flow
	flow.enter_stage(3, Vector3(0.0, 0.0, 16.0), false)
	flow._finish_stage()


func _clash_checks() -> void:
	_boss.jump_to_phase(3)
	var hull = _boss.ship.hull
	var spot: Vector3 = _boss.arena.point_at(0.3, 30.0, 1.0)
	Harness.put_ball(_game, spot)
	# He lets a bank that is about to burn go first.
	for _tick in int(12.0 / DT):
		if _boss.charging():
			break
		_boss.advance(DT)
	var plating_charging: float = _double.plating_of(hull)
	_double.strike(hull, "ram", _double.force_for("ram", 149.0))
	var held_149: bool = _boss.charging() and _boss.clashes == 0
	# The ram at 149 bounced off. Its sound has to be over before the next one can be told apart.
	for _tick in int(Rules.REBUFF_GAP / DT) + 1:
		_boss.advance(DT)
	var rebuffs: int = _boss.works.rebuffs
	_double.strike(hull, "ram", _double.force_for("ram", 151.0))
	var stunned_151: bool = _boss.stunned() and _boss.clashes == 1
	_report("the clash does not sound like a ram that bounced off", _boss.works.rebuffs == rebuffs, "%d" % (_boss.works.rebuffs - rebuffs))
	# The clash itself pays nothing, so he shows green only once the next ram counts.
	var green_early: bool = _boss.exposed() or _boss.plate_targets().any(func(row): return row.what == "ram")
	var plating_stunned: float = _double.plating_of(hull)
	for _tick in int(1.9 / DT):
		_boss.advance(DT)
	var still: bool = _boss.stunned()
	_report("after a clash he is green once a ram counts, not before", not green_early and _boss.exposed(), "at once %s, at 1.9 s %s" % [green_early, _boss.exposed()])
	for _tick in int(0.2 / DT) + 1:
		_boss.advance(DT)
	_report("clash threshold", plating_charging == 150.0 and held_149 and stunned_151 and plating_stunned < 1.0 and still and not _boss.stunned(),
		"charging bow plating %.0f; punch 149 kept the charge (%s), punch 151 stunned it (%s) with plating %.0f, stunned at 1.9 s %s, free at 2.1 s %s"
			% [plating_charging, held_149, stunned_151, plating_stunned, still, not _boss.stunned()])


func _quench_checks() -> void:
	_boss.jump_to_phase(2)
	var ring = null
	for _tick in int(8.0 / DT):
		for h in _boss.active_hazards():
			if h.attack_id == "slag_ring_a":
				ring = h
		if ring != null:
			break
		_boss.advance(DT)
	# A ball that rolls over a valve opens it. One that only lies on it would not.
	var valve: Vector3 = _boss.works.vents[0].global_position
	if not T.plant_active("--plant-shut-valve"):
		Harness.put_ball(_game, valve, (valve - _boss.arena.global_position).slide(Vector3.UP).normalized() * 8.0)
	_boss.advance(DT)
	var mid := (Arena.RING_A.x + Arena.RING_A.y) * 0.5
	Harness.put_ball(_game, _boss.arena.point_at(_boss.arena.angle_of(valve), mid, 1.0))
	# The run's clock goes along, or whatever hit him on the way would shield him from the iron for good.
	# On the crust until the iron has run for a second. After that there is still enough of it left to burn.
	for _tick in int(4.0 / DT):
		_boss.advance(DT)
		_game.run.advance(DT)
		if ring != null and ring.is_live() and ring.age > ring.warn_seconds + 1.0:
			break
	var drone_at: Vector3 = _boss.arena.point_at(1.0, 30.0, 1.0)
	var before_kill: Array = _boss.pickups_left()
	_game.run.record_kill("lobber", drone_at, 4)
	var dropped: Array = _boss.pickups_left().filter(func(p): return p["at"].distance_to(drone_at) < 1.0 and p["value"] == 4)
	_report("drone kill pays", _boss.pickups_left().size() == before_kill.size() + 1 and dropped.size() == 1,
		"a lobber drone killed in the arena dropped a pickup worth %d where it died" % (dropped[0]["value"] if dropped.size() > 0 else 0))
	var hits_on_crust := _slag_hits.size()
	var rode: bool = _game.codex.known(CodexEntries.QUENCH_RIDE)
	Harness.put_ball(_game, _boss.arena.point_at(_boss.arena.angle_of(valve) + PI, mid, 1.0))
	# A hot floor burns a ball that stays on it, not one that only touches it.
	for _tick in int((HotFloor.FIRST_S + 0.1) / DT):
		_boss.advance(DT)
		_game.run.advance(DT)
	var live: bool = is_instance_valid(ring) and ring.is_live()
	_report("quench ride", live and hits_on_crust == 0 and rode and _slag_hits.size() == 1 and _slag_hits[0]["inside"],
		"a valve cooled ring A under the ball: %d slag hits on the crust, codex %s; off the crust it hit %d time(s), inside the live ring drawn 1 s ahead: %s; still live %s"
			% [hits_on_crust, rode, _slag_hits.size(), _slag_hits[0]["inside"] if _slag_hits.size() > 0 else false, live])


func _death_checks() -> void:
	var flow = _game.flow
	_game.run.damage(99999.0, "test")
	var dead: String = flow.state_name()
	var can_t: bool = flow.can_replay_final_stage()
	var old_arena = _boss.arena
	flow.retry_stage()
	var retried: bool = flow.state_name() == "boss" and _boss.phase == 1 and _boss.hp == Rules.MAX_HP and _boss.arena != null and _boss.arena != old_arena
	_game.run.damage(99999.0, "test")
	var replayed: bool = flow.replay_stage(3)
	_report("death screen", dead == "dead" and can_t and retried and replayed and flow.state_name() == "stage" and _game.run.stage == 3 and _boss.state_name() == "idle" and _boss.arena == null,
		"death in the arena reads %s with T offered %s; R rebuilt the fight at full HP %s; T replayed stage 3 (%s, boss %s, arena freed %s)"
			% [dead, can_t, retried, flow.state_name(), _boss.state_name(), _boss.arena == null])
	_run_to_boss()


func _fight_to_the_end() -> void:
	_phases.clear()
	_log.clear()
	_states.clear()
	var flow = _game.flow
	flow.retry_stage()
	_states.append(flow.state_name())
	await _damage_alone()
	_phases.clear()
	flow.retry_stage()
	# What breaks him is his own iron: as many hits by it as the phase asks for.
	for phase in [1, 2, 3]:
		for i in Works.QUOTAS[phase]:
			_boss.works.score(phase, _boss.works.mouth())
			await physics_frame
	var order: Array = _phases.map(func(p): return p["phase"])
	var on_tick: bool = _phases.all(func(p): return p["live_phase"] == p["phase"] and p["phase_clock"] == 0.0)
	if T.plant_active("--plant-late-phase"):
		on_tick = false
	_report("hits by his own iron break every phase", order == [1, 2, 3, 4] and on_tick and _phases[3]["name"] == "chase",
		"phases %s, each published on the tick it began: %s" % [str(order), on_tick])
	var breaks: Array = _phases.slice(1).map(func(p): return p["spilled"])
	_report("phase breaks pay scrap", breaks.size() == 3 and breaks.all(func(v): return v >= Rules.BREAK_SPILL),
		"each phase break spilled scrap to roll up around the ship: %s (at least %d each)" % [str(breaks), Rules.BREAK_SPILL])
	await _chase()
	var crest: Node3D = _boss.crest()
	_report("crest", crest != null and crest.get_parent() == _game.player.roll_node() and _game.run.parts.has(Rules.CREST_PART),
		"the admiral's crest rides on the ball's roll node (%s) and the run holds %s" % [crest != null and crest.get_parent() == _game.player.roll_node(), Rules.CREST_PART])
	# The victory window is VICTORY_SECONDS plus the rout and sign-on flourishes' hold
	# (flourish_cues.gd, at most HOLD_CAP or what the rout's own row allows), and the summary waits up to
	# WIN_TELL_CAP more while the win is still being told (no frame runs inside this loop to finish it).
	var hold_cap := FlourishCues.HOLD_CAP
	for id in FlourishCues.matching("rout", "brindle"):
		hold_cap = maxf(hold_cap, float(FlourishRows.row(id).get("hold_cap", 0.0)))
	for _tick in int((flow.VICTORY_SECONDS + hold_cap + flow.WIN_TELL_CAP + 0.5) / DT):
		flow.physics_step(DT)
	var tail: Array[String] = []
	for s in _states:
		if tail.is_empty() or tail[-1] != s:
			tail.append(s)
	_report("victory then summary", tail.slice(-3) == ["boss", "victory", "summary"] and _boss.arena == null,
		"flow went %s after boss_defeated; arena freed on the summary %s" % [str(tail), _boss.arena == null])


# Boundless guns and a boundless ram into every opening, for longer than a phase once lasted under them.
func _damage_alone() -> void:
	var hull = _boss.ship.hull
	var openings := 0
	var rammed := -1
	while _boss.clock < DAMAGE_SECONDS:
		Harness.put_ball(_game, _above_cockpit())
		for target in _boss.ship.magnets + _boss.ship.caps:
			if not target.is_dead():
				_double.strike(target, "arc", 1.0e9)
		if not _boss.staggered():
			_double.strike(hull, "arc", 1.0e9)
		elif _boss._posture.staggers != rammed:
			rammed = _boss._posture.staggers
			openings += 1
			await physics_frame
			Harness.put_ball(_game, _above_cockpit())
			_double.strike(hull, "ram", 1.0e9)
		_boss.advance(DT)
	if T.plant_active("--plant-soft-hull"):
		_boss.works.score(1, _boss.works.mouth())
		_boss.works.score(1, _boss.works.mouth())
		_boss.works.score(1, _boss.works.mouth())
		_boss.works.score(1, _boss.works.mouth())
	_report("damage alone breaks no phase", openings > 1 and _boss.phase == 1 and _boss.hp == Rules.MAX_HP,
		"after %.0f s of boundless damage and %d openings: phase %d, health %.0f of %.0f" % [_boss.clock, openings, _boss.phase, _boss.hp, Rules.MAX_HP])


# He rides until the ball has touched him often enough: every case has to go first.
func _chase() -> void:
	var fastest := 0.0
	var began: float = _boss.clock
	while _boss.state_name() == "eject" and _boss.clock - began < LIMIT:
		if not _boss.scooter_landed() or _boss.clock < _flee_until:
			_boss.advance(DT)
			continue
		if _boss.phase_clock > WINDED_SECONDS:
			fastest = maxf(fastest, _boss.scooter_speed())
			Harness.put_ball(_game, _boss.scooter.global_position + Vector3.UP * 1.8)
			await physics_frame
			await physics_frame
			_flee_until = _boss.clock + Works.FLEE_S + 0.2
		_boss.advance(DT)
	if T.plant_active("--plant-fast-scooter"):
		fastest = _game.tuning.f("cruise")
	_report("defeat", _boss.state_name() == "defeated" and _log.any(func(line): return line.begins_with("defeated@")),
		"the chase ended %s after %.1f s: %s" % [_boss.state_name(), _boss.clock - began, str(_log)])
	_report("scooter pace", fastest > 0.0 and fastest < _game.tuning.f("cruise"),
		"winded, the scooter runs the ring at %.1f m/s at most, under cruise %.1f, so a ball at cruise closes on it" % [fastest, _game.tuning.f("cruise")])


# 2026-10-17 BRINDLE-HULL: the bodies follow the ship now, so the ball stands above the
# cockpit end of the moving hull. This is a trap of the test double, not of real play:
# boss_spawner_double.gd never calls judge_hit, so it routes a ram through contact_part,
# and a ram from above a vent cap becomes a cap hit that never cracks the cockpit. The
# old arena-centre spot only worked while the bodies stayed behind there.
func _above_cockpit() -> Vector3:
	return _boss.ship.to_global(Vector3(0.0, 40.0, 4.8))
