# smoke: solo timeout=1500s fixed-fps=60
extends SceneTree

# Whoever comes into a park sees it and feels the ball first: for eight seconds after the first roll nobody starts a
# blow, no danger mark shows and the health stays whole. Then the machines strike. A ball that never rolls is left alone
# for twenty seconds. A Warden's fight ends the peace, so does the player's first strike on a machine, and a run no player drives has none.
# Every park of the launch table is ridden straight on, past its own machines and mortar crews and a chaser put beside the
# road, for the first seconds of most parks are empty. Mortar crews that came one after the other also strike one after
# the other when the peace ends, also crews that had fired before a Warden fell. `--hz=60` rides at one tick rate only.
# PLANT --plant-no-peace -> [nobody starts a blow], [no danger mark shows]
# PLANT --plant-crews-together -> [the mortar crews do not fire as one]
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const ContinuedRun := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

const PEACE_S := 8.0
const STILL_S := 20.0
const ROLLS_MPS := 1.0
const AFTER_S := 30.0
const NEAR_M := 40.0
const RUN_SEED := 105
const AHEAD_M := 30.0
const BESIDE_M := 8.0
const CHASER_BESIDE_M := 14.0
const CREWS := 4
const CREWS_APART_S := 0.5
const CREWS_AHEAD_M := 14.0
const CREWS_BETWEEN_M := 6.0
const CREW_ROUND_S := 3.6
# How far apart two crews fire, and how long after the second one's warning the Warden falls: both warn, one warns
# while the other's shell flies, none warns.
const FIRED_CREWS := [[0.6, 0.2], [1.8, 0.2], [1.8, 1.5]]
# The same for crews close to a slow ball, which throw three shells at once after a shorter warning.
const NEAR_CREWS := [[0.6, 0.2], [1.8, 1.2]]
const NEAR_CREW_M := 7.0
const NEAR_CREW_MPS := 6.0
const RATES := [60, 90, 120]

var t := T.new("arrival_peace_test")
var _run: ContinuedRun
var _game
var _blows: Array[String] = []
var _fights := 0
var _strikes := 0
var _until_struck := -1


func _initialize() -> void:
	if not t.refused:
		_play.call_deferred()


func _play() -> void:
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		if not _asked(hz):
			continue
		Engine.physics_ticks_per_second = hz
		seed(1)
		_run = ContinuedRun.new(self, "arrival_peace")
		await _enter_as_a_player()
		var parks := ParkDefs.PARKS.size()
		t.eq("%d Hz: the launch table has six parks" % hz, parks, 6)
		for stage in range(1, parks + 1):
			if stage > 1:
				_game.flow.enter_stage(stage, _game.ctx.terrain.entry_heading(stage) * 14.0, false)
				_plant()
				await _run.built()
			await _rides("%d Hz, park %d" % [hz, stage])
		_game.flow.retry_stage()
		_plant()
		await _peaceful("%d Hz, a retry" % hz)
		await _continues("%d Hz, Continue" % hz)
		await _stands("%d Hz, a ball that stands" % hz)
		await _crews_take_turns("%d Hz, crews" % hz)
		for row: Array in FIRED_CREWS:
			await _fired_crews_take_turns("%d Hz, crews that fired %.1f s apart, a Warden falls %.1f s later" % [hz, row[0], row[1]], row[0], row[1])
		for row: Array in NEAR_CREWS:
			await _fired_crews_take_turns("%d Hz, crews near a slow ball that fired %.1f s apart, a Warden falls %.1f s later" % [hz, row[0], row[1]], row[0], row[1], true)
		await _meets_a_warden("%d Hz, a Warden" % hz)
		await _strikes_first("%d Hz, a strike" % hz)
		_game.bot_driven = true
		_game.flow.enter_stage(1, Vector3.ZERO, false)
		t.check("%d Hz: a run no player drives has no peace" % hz, not AttackBudget.at_peace())
		_run.close()
	Engine.physics_ticks_per_second = usual
	quit(t.verdict())


func _asked(hz: int) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			return int(arg.trim_prefix("--hz=")) == hz
	return true


func _enter_as_a_player() -> void:
	_boot()
	await _run.frames(2)
	_game.run.run_seed_override = RUN_SEED
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_plant()
	await _run.built()


func _boot() -> void:
	_game = _run.boot()
	_game.bot_driven = false
	_game.events.warden_engaged.connect(func(_stage: int): _fights += 1)
	_game.events.enemy_struck.connect(func(_foe: Node3D, _kind: String, _force: float): _strikes += 1)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}


func _plant() -> void:
	if T.plant_active("--plant-no-peace"):
		AttackBudget.end_peace()


func _rides(label: String) -> void:
	await _peaceful(label)
	_blows.clear()
	var waited := 0.0
	while _blows.is_empty() and waited < AFTER_S:
		if fmod(waited, 5.0) < 1.0 / Engine.physics_ticks_per_second:
			_put_beside_the_road()
		_listen()
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	t.check(label + ": afterwards they strike", not _blows.is_empty(), "%s after %.1f s" % [_blows.slice(0, 1), waited])
	_game.run.hp = _game.run.max_hp


func _put_beside_the_road() -> void:
	var way: Vector3 = _game.player.planar_velocity().normalized()
	for side: float in [-BESIDE_M, BESIDE_M]:
		var at: Vector3 = _game.player.ball_position() + way * AHEAD_M + way.cross(Vector3.UP) * side
		_game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))


# Mortar crews have a rule of their own for when to start. A chaser asks for its turn as every other machine does.
func _put_a_chaser() -> void:
	var way: Vector3 = _game.player.planar_velocity().normalized()
	var at: Vector3 = _game.player.ball_position() + way * AHEAD_M + way.cross(Vector3.UP) * CHASER_BESIDE_M
	_game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))


func _peaceful(label: String) -> void:
	_blows.clear()
	var whole: float = _game.run.hp
	var hits := []
	var hurt := func(amount: float, source: String) -> void: hits.append("%s %.1f" % [source, amount])
	_game.events.player_hit.connect(hurt)
	var marks := {}
	var near := {}
	var fights := _fights
	var strikes := _strikes
	_until_struck = strikes
	var rolled := -1
	var ticks := 0
	while rolled < _ticks(PEACE_S - 0.1) and ticks < _ticks(STILL_S):
		_listen()
		await physics_frame
		ticks += 1
		if _fights > fights or _strikes > strikes:
			break
		if rolled >= 0:
			rolled += 1
			if rolled in [_ticks(1.0), _ticks(3.0)]:
				_put_beside_the_road()
			if rolled == _ticks(1.0):
				_put_a_chaser()
		elif _game.player.state.grounded and _game.player.planar_velocity().length() >= ROLLS_MPS:
			rolled = 0
		for mark in get_nodes_in_group(Threat.GROUP):
			if mark is Node3D and mark.is_visible_in_tree():
				marks["%s of %s" % [mark.name, mark.get_parent().name]] = true
		for shot in get_nodes_in_group("enemy_shot"):
			marks[String(shot.name)] = true
		for foe in get_nodes_in_group("enemy"):
			if foe.global_position.distance_to(_game.player.ball_position()) < NEAR_M:
				near[foe.get_instance_id()] = foe.kind
	_until_struck = -1
	_game.events.player_hit.disconnect(hurt)
	print("%s: rolled %.1f s, %d m/s, machines within %d m: %s%s" % [label, float(rolled) / Engine.physics_ticks_per_second,
		_game.player.planar_velocity().length(), NEAR_M, near.values(), ", a Warden's fight began" if _fights > fights else ", the ball struck one" if _strikes > strikes else ""])
	t.check(label + ": the ball rolls", rolled > 0)
	t.eq(label + ": nobody starts a blow", _blows, [] as Array[String])
	t.eq(label + ": no danger mark shows", marks.keys(), [])
	t.check(label + ": the health is whole", _game.run.hp >= whole and hits.is_empty(), "%.1f of %.1f, %s" % [_game.run.hp, whole, hits])


func _continues(label: String) -> void:
	_game.flow.keep_now()
	_run.close()
	_boot()
	await _run.frames(2)
	t.check(label + ": the run goes on", _game.flow.resume_run())
	_plant()
	await _run.built()
	await _peaceful(label)


func _stands(label: String) -> void:
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	_plant()
	var from: Vector3 = _game.player.ball_position()
	var held := 0
	while held < _ticks(STILL_S + 5.0):
		_game.player.reset_to(from, Vector3.ZERO)
		await physics_frame
		if not AttackBudget.at_peace():
			break
		held += 1
	t.near(label + ": is left alone for twenty seconds", float(held) / Engine.physics_ticks_per_second, STILL_S, 0.2)


# The ball keeps its speed on the spot, so every crew has it in range all the time.
func _crews_take_turns(label: String) -> void:
	var way: Vector3 = _game.ctx.terrain.entry_heading(1) * 14.0
	_game.flow.enter_stage(1, way, false)
	await _run.built()
	while not _game.player.state.grounded or _game.player.planar_velocity().length() < ROLLS_MPS:
		await physics_frame
	await _run.ticks(2)
	var from: Vector3 = _game.player.ball_position()
	var starts: Array[int] = []
	var put := 0
	var after := 0
	for tick in _ticks(STILL_S):
		if put < CREWS and (tick >= _ticks(CREWS_APART_S) * put or T.plant_active("--plant-crews-together")):
			var at := from + way.normalized() * (CREWS_AHEAD_M + CREWS_BETWEEN_M * put)
			var crew = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
			crew.attack_phase.connect(func(facts: Dictionary) -> void:
				if facts.phase == "windup":
					starts.append(Engine.get_physics_frames()))
			put += 1
		_game.player.reset_to(from, way)
		await physics_frame
		after += int(not AttackBudget.at_peace())
		if after > _ticks(4.0):
			break
	var gaps := range(1, starts.size()).map(func(i: int) -> float: return snappedf(float(starts[i] - starts[i - 1]) / Engine.physics_ticks_per_second, 0.01))
	t.check(label + ": they strike after the peace", starts.size() >= CREWS, str(starts.size()))
	t.check(label + ": the mortar crews do not fire as one", not gaps.is_empty() and gaps.min() >= CREWS_APART_S * 0.5, "%s s apart" % [gaps])


# A fallen Warden brings a second peace. Two crews that have fired before it are as far apart after it as they were.
func _fired_crews_take_turns(label: String, apart_s: float, falls_s: float, near := false) -> void:
	var way: Vector3 = _game.ctx.terrain.entry_heading(1) * 14.0
	_game.flow.enter_stage(1, way, false)
	await _run.built()
	while not _game.player.state.grounded or _game.player.planar_velocity().length() < ROLLS_MPS:
		await physics_frame
	AttackBudget.end_peace()
	var from: Vector3 = _game.player.ball_position()
	var crews := []
	var warned := [[], []]
	var tick := 0
	var falls := -1
	var after := 0
	while after < _ticks(CREW_ROUND_S + 1.0) and tick < _ticks(40.0):
		if crews.size() < 2 and tick >= _ticks(apart_s) * crews.size():
			var at := from + way.normalized() * (CREWS_AHEAD_M + CREWS_BETWEEN_M * crews.size())
			if near:
				at = from + way.normalized().rotated(Vector3.UP, [-0.7, 0.7][crews.size()]) * NEAR_CREW_M
			var crew = _game.combat.spawn_enemy("lobber", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
			var heard: Array = warned[crews.size()]
			crew.attack_phase.connect(func(facts: Dictionary) -> void:
				if facts.phase == "windup":
					heard.append(Engine.get_physics_frames()))
			crews.append(crew)
		if falls < 0 and warned[1].size() == 2:
			falls = tick + _ticks(falls_s)
		if tick == falls:
			t.check(label + ": both have fired", crews.all(func(crew) -> bool: return crew.cluster_shots > 0 if near else crew.shots > 0))
			_game.combat.warden_fell(from)
			for heard: Array in warned:
				heard.clear()
		_game.player.reset_to(from, way.normalized() * NEAR_CREW_MPS if near else way)
		_game.run.hp = _game.run.max_hp
		await physics_frame
		tick += 1
		after += int(falls >= 0 and tick > falls and not AttackBudget.at_peace())
	var both: bool = warned.all(func(heard: Array) -> bool: return not heard.is_empty())
	t.check(label + ": both strike after the peace", both, str(warned))
	if both:
		var gap := fposmod(float(warned[1][0] - warned[0][0]) / Engine.physics_ticks_per_second, CREW_ROUND_S)
		t.near(label + ": they keep their distance", gap, apart_s, 0.15)


func _meets_a_warden(label: String) -> void:
	_game.flow.enter_stage(1, _game.ctx.terrain.entry_heading(1) * 14.0, false)
	await _run.built()
	t.check(label + ": there is a peace to end", AttackBudget.at_peace())
	var fights := _fights
	_game.flow.open_warden_fight()
	t.check(label + ": its fight ends the peace", _fights == fights + 1 and not AttackBudget.at_peace())
	await _run.ticks(_ticks(2.0))
	t.check(label + ": and the first roll brings none back", not AttackBudget.at_peace())


# A machine put in the way is rammed: from then on it and its crew may answer.
func _strikes_first(label: String) -> void:
	_game.flow.enter_stage(1, _game.ctx.terrain.entry_heading(1) * 14.0, false)
	await _run.built()
	while not _game.player.state.grounded or _game.player.planar_velocity().length() < ROLLS_MPS:
		await physics_frame
	await _run.ticks(_ticks(0.5))
	t.check(label + ": there is a peace to end", AttackBudget.at_peace())
	var way: Vector3 = _game.player.planar_velocity().normalized()
	var at: Vector3 = _game.player.ball_position() + way * AHEAD_M
	var foe = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(at.x, at.z, 1.5))
	_put_beside_the_road()
	var strikes := _strikes
	for i in _ticks(5.0):
		if _strikes > strikes:
			break
		_game.player.set_velocity_now((foe.global_position - _game.player.ball_position()).normalized() * 20.0, "test")
		await physics_frame
	await _run.ticks(2)
	t.check(label + ": the ball strikes a machine", _strikes > strikes)
	t.check(label + ": the first strike ends the peace", not AttackBudget.at_peace())
	_blows.clear()
	for i in _ticks(10.0):
		_listen()
		await physics_frame
		if not _blows.is_empty():
			break
	t.check(label + ": and somebody answers", not _blows.is_empty(), str(_blows))
	AttackBudget.make_peace(5.0)
	_game.events.enemy_struck.emit(foe if is_instance_valid(foe) else _game.flow.warden, "ram", 1.0)
	t.check(label + ": a strike ends no other peace", AttackBudget.at_peace())


# Hears every machine that is there, also the ones another one brings.
func _listen() -> void:
	for foe in get_nodes_in_group("enemy"):
		if foe.kind != "warden" and not foe.attack_phase.is_connected(_on_phase):
			foe.attack_phase.connect(_on_phase.bind(foe.kind))


func _on_phase(facts: Dictionary, kind: String) -> void:
	# An answer may begin in the very tick of the strike.
	var answers: bool = _until_struck >= 0 and _strikes > _until_struck
	if facts.phase in ["windup", "strike"] and not answers:
		_blows.append("%s %s" % [kind, facts.phase])


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)
