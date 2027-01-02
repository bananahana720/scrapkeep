extends SceneTree
# guards: src/boss/crane_load.gd _rams step
# guards: src/boss/boss.gd _commit_charge
# guards: src/boss/hazard.gd step

const Ship := preload("res://src/boss/requisition.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const Hazard := preload("res://src/boss/hazard.gd")

# Every Brindle attack is announced at least 1.0 s before it can land, and it lands only
# inside the geometry it drew. The ball is put inside each new threat the moment it is
# committed, so a hit that came early or outside its drawing would show up. Covers the
# crane sweeps, the slag rings and the charges. Driven tick by tick.
#
# A cued follow-up (fight_phases.gd: the Furnace reprise, the Scuttle hook turn) draws a
# short tell, at least FightPhases.CUED_WARN, after its ratchet cue; its 1.0 s is counted
# from the cue, which is announced on attack_cued.
#
# His jump off the broken ship is announced the same way. It draws the mark of its landing
# instead of a threat, so every announcement has something on the floor that it speaks of.
# PLANT --plant-bare-cue -> [announced ahead]

const DT := 1.0 / 90.0
const MIN_WARN := 1.0
const PHASE_SECONDS := [26.0, 26.0, 30.0]
const FAMILIES := {"brindle_slag": "slag", "brindle_charge": "charge", "crane": "crane"}

var _game
var _boss
var _failures := 0
var _rewinds: Array[float] = []
var _lifts: Array[float] = []
var _cranes_until := 0.0
var _started := false
var _hits := {"crane": [], "slag": [], "charge": []}
var _announced: Array = []
var _seen := {}
# threat -> seconds on the boss clock from its first tick on the floor until it could hurt.
var _warned := {}
# attack id -> [boss clock at the cue, seconds it announced]; cued -> the follow-ups seen.
var _cues := {}
var _stopped := false
var _cued := {"slag": 0, "charge": 0}
var _short_cued := 0


func _initialize() -> void:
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
	Harness.install(_game)
	_boss = _game.boss
	_game.ctx.calm = false
	_game.player.source = Intent.Scripted.new()
	_game.events.player_hit.connect(func(_a: float, source: String): _record(source))
	# Health is lost on the sweep. The hook takes its load after the rewind, even on a dodge.
	_game.events.scrap_lost.connect(func(_a: int, _at: Vector3, _t: int, cause: String):
		if cause == "crane":
			_lifts.append(_boss.clock)
	)
	_game.events.attack_cued.connect(func(_fight: String, id: String, s: float): _cues[id] = [_boss.clock, s])
	_game.events.boss_attack_telegraphed.connect(func(id: String, s: float):
		_announced.append([id, _ahead(id, s)])
		if id == "crane_sweep":
			_rewinds.append(_boss.clock + s + Rules.CRANE_SWEEP + Ship.REWIND_SECONDS)
	)
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	for phase in 3:
		if phase > 0:
			_boss.jump_to_phase(phase + 1)
		var until: float = _boss.clock + PHASE_SECONDS[phase]
		if phase == 0:
			_cranes_until = until
		while _boss.clock < until:
			_expose()
			if phase == 2:
				_stop_one_run_short()
			_boss.advance(DT)
			# The pause between two big hits runs on the run's own clock.
			_game.run.advance(DT)
			_game.run.heal(1000.0)
			if _game.run.mass < 200.0:
				_game.run.add_scrap(300, Vector3.ZERO)
		# What he drew on the last tick counts too.
		_expose()
	if OS.get_cmdline_user_args().has("--plant-bare-cue"):
		_game.events.boss_attack_telegraphed.emit("charge", 2.0)
	_finish()
	print("boss_telegraph_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if _failures == 0 else 1)
	return false


# The newest threat decides where the ball sits: inside it from the tick it is drawn.
func _expose() -> void:
	var newest = null
	for h in _boss.active_hazards():
		if h.cued and not _seen.has(h.get_instance_id()):
			_cued["slag" if h.attack_id.begins_with("slag") else "charge"] += 1
			if h.warn_seconds < FightPhases.CUED_WARN - 1e-6:
				_short_cued += 1
		@warning_ignore("unsafe_method_access")
		if not _seen.has(h.get_instance_id()):
			var mark: Hazard = h
			var _linked := mark.went_live.connect(_went_live.bind(mark.get_instance_id(), _boss.clock))
		_seen[h.get_instance_id()] = h.attack_id
		if newest == null or h.age < newest.age:
			newest = h
	var landing = _boss.eject_mark()
	if landing != null:
		_seen[landing.get_instance_id()] = "eject"
	var spot: Vector3
	if newest == null:
		var ship: Vector3 = _boss.ship.global_position
		var out: Vector3 = Vector3(ship.x - _boss.arena.global_position.x, 0.0, ship.z - _boss.arena.global_position.z).normalized()
		spot = ship + out * 10.0
	else:
		match newest.shape:
			Hazard.Shape.SECTOR:
				var mid: float = lerpf(newest.a_from, newest.a_to, 0.5)
				spot = newest.centre + Vector3(cos(mid), 0.0, sin(mid)) * (newest.r_in + newest.r_out) * 0.5
			Hazard.Shape.ANNULUS:
				spot = newest.centre + Vector3(-1.0, 0.0, 0.0) * (newest.r_in + newest.r_out) * 0.5
			Hazard.Shape.LANE:
				spot = newest.centre + newest.heading * newest.length * 0.6
	Harness.put_ball(_game, Vector3(spot.x, _boss.arena.ground(spot) + 1.0, spot.z))
	_game.player.body().external_accel = Vector3.ZERO


# He turns for a second run only after one that ended short of the wall, and he takes care to find a lane that does not.
# So the test ends his first run after 20 m.
func _stop_one_run_short() -> void:
	if _stopped or not _boss.charging():
		return
	_stopped = true
	_boss.end_run_after(20.0)


func _record(source: String) -> void:
	if not FAMILIES.has(source):
		return
	var family: String = FAMILIES[source]
	var ball: Vector3 = _game.player.shown_position()
	var drawn := -1.0
	for h in _boss.active_hazards():
		if h.attack_id.begins_with(family) and h.is_live() and h.contains(ball):
			# It is first seen on the tick after it was laid, and steps once more before it strikes.
			@warning_ignore("unsafe_method_access")
			drawn = maxf(drawn, float(_warned.get(h.get_instance_id(), -1.0)) + 2.0 * DT + (FightPhases.CUE_LEAD if h.cued else 0.0))
	_hits[family].append(drawn)


func _went_live(id: int, since: float) -> void:
	_warned[id] = _boss.clock - since


# Seconds from the first warning to the hit: the bus's own, or, for a follow-up its cue
# announced within CUE_LEAD, the cue's own lead.
func _ahead(id: String, seconds: float) -> float:
	for key in _cues:
		var since: float = _boss.clock - float(_cues[key][0])
		if id.begins_with(String(key)) and since <= FightPhases.CUE_LEAD + 0.02:
			return maxf(seconds, float(_cues[key][1]))
	return seconds


func _finish() -> void:
	# A sweep still turning when the watch ends has not come to its lift yet.
	var due: Array[float] = _rewinds.filter(func(at: float): return at < _cranes_until - DT)
	var on_time := _lifts.size() == due.size() and _lifts.size() >= 2
	for i in mini(_lifts.size(), due.size()):
		on_time = on_time and absf(_lifts[i] - due[i]) < 2.0 * DT
	_report("loads rise after a complete rewind", on_time, "loads %s, expected %s" % [_lifts, due])
	_report("cued follow-ups", _cued["slag"] >= 1 and _cued["charge"] >= 1 and _short_cued == 0,
		"%d Furnace reprises and %d Scuttle hook turns, %d drawn under %.1f s"
			% [_cued["slag"], _cued["charge"], _short_cued, FightPhases.CUED_WARN])
	for family in ["crane", "slag", "charge"]:
		var hits: Array = _hits[family]
		var early: Array = hits.filter(func(w): return w < MIN_WARN)
		_report("%s telegraph" % family, hits.size() >= 2 and early.is_empty(),
			"%d %s hits, each inside a live committed area drawn for at least %.1f s before it went live (%d outside or early)"
				% [hits.size(), family, MIN_WARN, early.size()])
	var short := _announced.filter(func(a): return a[1] < MIN_WARN)
	var jumps := _announced.filter(func(a): return a[0] == "eject").size()
	_report("announced ahead", _announced.size() == _seen.size() and jumps == _seen.values().count("eject") and short.is_empty(),
		"%d threats and landings drawn and %d announced on the bus, %d of them his jump, the shortest %.2f s ahead"
			% [_seen.size(), _announced.size(), jumps, _announced.map(func(a): return a[1]).min() if not _announced.is_empty() else -1.0])
