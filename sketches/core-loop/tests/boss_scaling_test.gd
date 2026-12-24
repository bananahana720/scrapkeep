extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const T := preload("res://tests/support/t.gd")

# Brindle does not scale: his four chunks are the same for a bare ball and a built one.
# The hull plate is the posture rule's plating (98 glances short of 110 and moves the bar
# less than 144; a gun never takes a chunk). Nothing is written about it: the fight shows itself, so the
# objective line stays empty from the entry on. A crane's sweep is announced a full second ahead, hits a
# ball that stays in its sector once for scrap or health, and never pins or holds it. Driven tick by tick.
# PLANT --plant-old-line -> [no objective line]
# PLANT --plant-short-warning -> [crane telegraph]
# PLANT --plant-free-hit -> [crane hit costs]
# PLANT --plant-held-ball -> [crane never pins]

const DT := 1.0 / 90.0
const ROLL := 18.0

var _game
var _double
var _boss
var _failures := 0
var _started := false
var _deflected: Array = []
var _hits: Array = []
var _telegraphs: Array = []


func _initialize() -> void:
	# This pins crane mechanics, not cadence: at the tuned 0.6x crane period the other crane's
	# sweep comes round while the undodging test ball rolls the trail. The band table measures
	# the tuned fight; here Brindle's period and damage lists sit at identity.
	ChallengeDials.set_overrides({"brindle.period_by_phase": [1.0, 1.0, 1.0, 1.0], "brindle.damage_by_phase": [1.0, 1.0, 1.0, 1.0]})
	_game = Game.new()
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
	events.strike_deflected.connect(func(_e, _k, punch: float, plating: float): _deflected.append([punch, plating]))
	events.player_hit.connect(_on_hit)
	events.boss_attack_telegraphed.connect(func(id: String, s: float): _telegraphs.append([id, s, _boss.clock]))
	_run_checks()
	print("boss_scaling_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return false


# Every crane hit must happen inside a live crane sector that was drawn at least 1 s.
func _on_hit(_amount: float, source: String) -> void:
	if source != "crane":
		return
	var ball: Vector3 = _game.player.ball_position()
	_hits.append(_boss.active_hazards().any(func(h):
		return h.attack_id.begins_with("crane") and h.is_live() and h.age >= 1.0 and h.contains(ball)))


func _run_checks() -> void:
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	var bare: float = _boss.max_hp
	_double.punch_override = 77.0
	_boss.advance(DT)
	var shown: String = _boss.ship.plate.text
	_report("hull readout", shown == "BRINDLE · plating 110" and _game.flow.boss_plating == 110.0 and _game.flow.boss_active,
		"at arena entry the plate reads \"%s\", flow.boss_plating %.0f" % [shown, _game.flow.boss_plating])
	# The line is drawn from this reading, and without words nothing is drawn, no frame either.
	var written: Array = []
	for phase in [1, 2, 3]:
		_boss.jump_to_phase(phase)
		_boss.advance(DT)
		written.append(_game.hud.objective_reading()["words"])
	if T.plant_active("--plant-old-line"):
		written[0] = _game.flow.objective_text()
	_report("no objective line", _boss.objective_text() == "" and written == ["", "", ""], "written in the three phases: %s" % [written])
	_boss.jump_to_phase(1)
	_double.punch_override = -1.0

	var hull = _boss.ship.hull
	var before: float = _boss.posture()
	_double.strike(hull, "arc", 98.0)
	var chip: float = _boss.posture() - before
	var deflected_98: bool = _deflected.size() == 1 and is_equal_approx(_deflected[0][0], 98.0) and _deflected[0][1] == 110.0
	before = _boss.posture()
	_double.strike(hull, "arc", 144.0)
	var full: float = _boss.posture() - before
	_report("hull plating 110", chip > 0.0 and full > chip and deflected_98 and _deflected.size() == 1 and _boss.chunks_left() == 4 and _boss.hp == bare,
		"punch 98 moved the bar %.2f (deflected against %s), punch 144 moved it %.2f; chunks left %d, hp %.0f"
			% [chip, str(_deflected[0]) if _deflected.size() > 0 else "none", full, _boss.chunks_left(), _boss.hp])

	_game.flow.new_run()
	for i in 12:
		_game.run.add_part("test_part_%d" % i, "test")
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	_report("fixed hp", _boss.max_hp == bare and _boss.hp == bare and _game.run.parts.size() == 12,
		"max hp %.0f with 0 parts and %.0f with %d parts (heft %.2f)" % [bare, _boss.max_hp, _game.run.parts.size(), _game.run.heft()])

	_crane_checks()


func _crane_checks() -> void:
	_game.ctx.calm = false
	for i in 2:
		_game.flow.new_run()
		Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
		_game.run.add_scrap(150, Vector3.ZERO)
		_crane_check(i)


# The ball waits 10 m out from crane i until that crane has fixed its sector, and then rolls: only its speed
# is set, its place stays, so the sweep has to pass over it.
func _crane_check(i: int) -> void:
	_hits.clear()
	_telegraphs.clear()
	var had: Array = [_game.run.mass, _game.run.hp]
	var began := -INF
	var marked_at := -1.0
	var rolling := false
	var after := 0
	for tick in ceili(20.0 / DT):
		var mark = null
		for h in _boss.active_hazards():
			if h.attack_id == "crane_%d" % i:
				mark = h
		if mark == null and _hits.is_empty():
			var pivot: Vector3 = _boss.ship.pivot(i)
			var spot: Vector3 = pivot + (pivot - _boss.ship.global_position).slide(Vector3.UP).normalized() * 10.0
			Harness.put_ball(_game, Vector3(spot.x, _boss.arena.ground(spot) + 1.0, spot.z))
			rolling = false
			marked_at = -1.0
		elif mark != null and not rolling and not mark.aiming():
			Harness.put_ball(_game, _game.player.ball_position(), Vector3.RIGHT * ROLL)
			rolling = true
		if mark != null and marked_at < 0.0:
			marked_at = _boss.clock
		_boss.advance(DT)
		# With the run's clock, or the other crane's hit would shield him from this one for good.
		_game.run.advance(DT)
		# The other crane may get him first, while he still waits for this one.
		if not rolling:
			_hits.clear()
			had = [_game.run.mass, _game.run.hp]
		if not _hits.is_empty():
			if after == 0:
				began = _boss.clock - marked_at
			after += 1
			if after * DT > Rules.CRANE_SWEEP:
				break
	var name := "crane %d" % i
	if _hits.is_empty():
		_report("crane hit costs", false, name + " never hit a ball waiting in its sector")
		return
	if T.plant_active("--plant-short-warning"):
		began -= 1.0
	var warned: Array = _telegraphs.filter(func(t): return t[0] == "crane_sweep").map(func(t): return snappedf(t[1], 0.01))
	_report("crane telegraph", began >= 1.0 and warned.all(func(s): return s >= 1.0),
		"%s: announced %s s ahead, the hit came %.2f s after its mark" % [name, warned, began])
	var cost: float = had[0] - _game.run.mass + had[1] - _game.run.hp
	if T.plant_active("--plant-free-hit"):
		cost = 0.0
	_report("crane hit costs", cost > 0.0 and _hits == [true],
		"%s: %.0f scrap and %.0f health gone in one sweep, hits inside a live sector: %s" % [name, had[0] - _game.run.mass, had[1] - _game.run.hp, _hits])
	var body = _game.player.body()
	var speed: Vector3 = body.linear_velocity
	if T.plant_active("--plant-held-ball"):
		speed = Vector3.ZERO
	_report("crane never pins", speed.slide(Vector3.UP).is_equal_approx(Vector3.RIGHT * ROLL) and not body.freeze and body.external_accel == Vector3.ZERO,
		"%s: the ball rolls on at %.2f m/s after the sweep, pulled by %s" % [name, speed.slide(Vector3.UP).length(), body.external_accel])
