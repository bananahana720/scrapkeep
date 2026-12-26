extends SceneTree
# smoke: timeout=300s
# PLANT --plant-late-strike -> [chaser0_warning]

const Game := preload("res://src/game.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")

# Attack facts, packet 1 (DESIGN-NOTES, "Attack facts, enemies"): a mapped enemy's attack
# publishes attack_phase with a unique instance id, its ATTACK_ROWS id, its phase and the
# committed geometry and progress the telegraph draws and tests.
# - Chaser: windup, strike, recover on row E01; two overlapping lunges get two ids; the
#   published geometry equals what the telegraph tests at 25, 50 and 95 percent.
# - A knocked or killed wind-up publishes cancelled.
# - Lobber (packet 2): windup with uncommitted aim whose progress equals lobber.gd's public
#   charge on every tick and climbs to full before the shot; then strike, committed with
#   geometry equal to the shell Telegraph's own descriptor (hit test agreeing inside, on the
#   edge and outside the landing ring); then recover, on row E02; a kill in the wind-up cancels.
# - Damage: a chaser lunge that lands emits hit_player with Chaser.DAMAGE.
# - A counter (the mag trapper) publishes the same phases from its own loop, row E05.
# - The warning a player gets is the written one: from wind-up to strike it lasts what TelegraphRecord says, and the
#   lunge's lane has its written length and width.
# It all plays in a park the player really gets. Only the two lunges at once need the attackers' budget off: the first
# stage lets one machine attack at a time.

const LIMIT_S := 12.0
const OFFSET := Vector3(8.0, 0.0, 0.0)
const FRACTIONS := [0.25, 0.5, 0.95]
const LAST_STAGE := 8
# Two ticks at 60 Hz.
const WARNING_SPARE_S := 0.034
const HALF_CHARGED := 0.5
# In the Warden's reach, and off its own body.
const BY_WARDEN_M := 12.0
const AWAY_M := 120.0

var _game
var _ctx
var _failures := 0
var _stage := -1
var _ticks := 0
var _ball := Vector3.ZERO
var _log: Array = []
var _units: Array = []
var _open := {}
var _max_open := 0
var _all_ids: Array = []
var _sampled := {}
var _lane := {}
var _stage_done := false
var _acted := false
var _seen := {}
var _hits: Array = []
var _shell := {}
var _charge_ticks := 0
var _charge_bad: Array = []
var _charge_last := 0.0
var _charge_fell := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _report(check: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [check, detail, "PASS" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _physics_process(_delta: float) -> bool:
	if _game.flow == null or _stage > LAST_STAGE:
		return false
	if _stage < 0:
		_setup()
		return _next_stage()
	_ticks += 1
	_observe()
	if _stage_done or _ticks > LIMIT_S * Engine.physics_ticks_per_second:
		_judge()
		return _next_stage()
	return false


func _setup() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.trim_prefix("--hz="))
	_ctx = _game.ctx
	_ctx.calm = true
	var pilot: Resource = _game.flow.classes[0].duplicate()
	pilot.base_hp = 99999.0
	_game.flow.launch_from_title(pilot)
	var spawn: Vector3 = _ctx.terrain.spawn_point(1)
	_ball = _ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)


func _next_stage() -> bool:
	for unit in _units:
		if is_instance_valid(unit):
			unit.free()
	_units.clear()
	_stage += 1
	_ticks = 0
	_log = []
	_open.clear()
	_sampled.clear()
	_stage_done = false
	_acted = false
	_seen = {}
	# Each stage is its own encounter: the attacker budget's 0.2 s gap between warnings (SQ2) must
	# not carry over from the last stage's cancelled windup into this one's first ask.
	root.remove_meta("attack_budget_last")
	if _stage > LAST_STAGE + 1:
		return false
	if _stage > LAST_STAGE:
		return _finish()
	_game.player.reset_to(_ball)
	if _stage == 0:
		_game.set_meta(AttackBudget.OFF_META, true)
	else:
		_game.remove_meta(AttackBudget.OFF_META)
	match _stage:
		0:
			_spawn("chaser", OFFSET)
			_spawn("chaser", Vector3(0.0, 0.0, 8.0))
		1, 2:
			_spawn("chaser", OFFSET)
		3, 4:
			_spawn("lobber", Vector3(15.0, 0.0, 0.0))
			_units[0]._clock = Lobber.CYCLE - Lobber.TELEGRAPH - 0.05
		5, 6:
			_spawn("mag_trapper", OFFSET)
			_units[0]._rest = 0.3
		7:
			_hits = []
			_spawn("chaser", OFFSET)
			_units[0].hit_player.connect(func(amount: float, shove: Vector3) -> void: _hits.append([amount, shove.snappedf(0.01)]))
		8:
			_spawn("chaser", OFFSET)
	return false


func _spawn(kind: String, offset: Vector3) -> void:
	var at: Vector3 = _ball + offset
	var unit: Node3D = _ctx.spawner.spawn_enemy(kind, _ctx.terrain.drop_point(at.x, at.z, 1.8))
	_units.append(unit)
	_log.append([])
	if unit.has_signal("attack_phase"):
		unit.attack_phase.connect(_on_phase.bind(_units.size() - 1))


func _on_phase(facts: Dictionary, index: int) -> void:
	facts["tick"] = _ticks
	_log[index].append(facts)
	if _stage == 3 and facts["phase"] == "strike":
		_capture_shell()
	_all_ids.append([_stage, facts["instance"], facts["phase"]])
	if facts["phase"] == "windup":
		_open[facts["instance"]] = true
		_max_open = maxi(_max_open, _open.size())
	else:
		if facts["phase"] == "cancelled" or facts["phase"] == "recover":
			_open.erase(facts["instance"])


# At the strike the shell already exists: keep its Telegraph's own descriptor and check the
# published geometry against that Telegraph's hit test right away, while the ring is live.
func _capture_shell() -> void:
	for shell in get_nodes_in_group("enemy_shot"):
		if shell.get("ring") != null and is_instance_valid(shell.ring):
			var d: Dictionary = shell.ring.descriptor()
			_shell = {"descriptor": d, "agree": _agree_ring(d, shell.ring)}


func _agree_ring(d: Dictionary, tele: Node3D) -> bool:
	var points: Array = []
	for f in [0.0, 0.5, 0.98, 1.02, 1.5]:
		points.append(d["centre"] + Vector3.RIGHT * d["r_out"] * f)
		points.append(d["centre"] + Vector3.BACK * d["r_out"] * f)
	for p in points:
		var q := _ground(p)
		if _inside(d, q) != tele.contains(q):
			return false
	return true


func _phases(index: int) -> Array:
	var phases: Array = []
	for facts in _log[index]:
		phases.append(facts["phase"])
	return phases


func _observe() -> void:
	var first = _units[0]
	if not is_instance_valid(first):
		_stage_done = true
		print("unit freed at stage %d tick %d" % [_stage, _ticks])
		return
	var lane = first.telegraph() if first.has_method("telegraph") else null
	if _stage == 0 and lane != null and _lane.is_empty():
		_lane = {"length": lane.length, "width": lane.width}
	if _stage == 3:
		_observe_charge(first)
	var state: String = first.state_name() if first.has_method("state_name") else ""
	if state != "":
		_seen[state] = true
	# Every trigger below reads the enemy's own state, never a fact.
	match _stage:
		0:
			# The ball leaves once both warn, so far that neither meets it and its gun reaches neither.
			if not _acted and is_instance_valid(_units[1]) and _units[0].telegraph() != null and _units[1].telegraph() != null:
				_acted = true
				_game.player.reset_to(_ctx.terrain.drop_point(_ball.x, _ball.z - AWAY_M, 1.05))
			_sample_chaser(_units[0])
			if _seen.has("recover") and is_instance_valid(_units[1]) and _units[1].state_name() == "recover" and state == "recover":
				_stage_done = true
		1:
			if not _acted and state == "windup" and first.telegraph() != null:
				_acted = true
				first.knock(Vector3.RIGHT, 400.0)
			elif _acted and state == "recover":
				_stage_done = true
		2:
			if state == "windup":
				first.take_damage(100000.0)
				_stage_done = true
		3:
			if first.shots > 0:
				_stage_done = true
		4:
			if first.charge > HALF_CHARGED:
				first.take_damage(100000.0)
				_stage_done = true
		5:
			if _seen.has("live") and state == "roam":
				_stage_done = true
		6:
			if not _acted and state == "warn" and first.telegraph() != null:
				_acted = true
				first.knock(Vector3.RIGHT, 400.0)
			elif _acted and state == "roam":
				_stage_done = true
		7:
			if not _hits.is_empty() and state == "recover":
				_stage_done = true
		8:
			# A ball that is fast as the wind-up begins: it leaves, and only the length of this warning is asked for.
			if state == "chase":
				_game.player.reset_to(_ball, Vector3.LEFT * (Chaser.PATIENT_BELOW + 2.0))
			elif _seen.has("recover"):
				_stage_done = true


# Each tick of the wind-up, the fact's progress must be the lobber's public charge, and it only climbs.
func _observe_charge(lobber) -> void:
	var facts: Dictionary = lobber.attack_facts()
	if facts.is_empty() or facts["phase"] != "windup":
		return
	_charge_ticks += 1
	var progress := float(facts["progress"])
	if not is_equal_approx(progress, lobber.charge):
		_charge_bad.append("tick %d: progress %.4f vs charge %.4f" % [_ticks, progress, lobber.charge])
	_charge_fell = _charge_fell or progress < _charge_last
	_charge_last = progress


# The seconds between the wind-up and the strike of one attack, against its written warning.
func _judge_warning(check: String, facts: Array, written: float) -> void:
	var seconds := -1.0
	if facts.size() > 1 and facts[1]["phase"] == "strike":
		seconds = float(facts[1]["tick"] - facts[0]["tick"]) / Engine.physics_ticks_per_second
	_report(check, absf(seconds - written) <= WARNING_SPARE_S, "the warning lasts %.3f s, written %.3f s" % [seconds, written])


func _inside(d: Dictionary, p: Vector3) -> bool:
	var flat := Vector3(p.x - d["centre"].x, 0.0, p.z - d["centre"].z)
	if d["form"] == "lane":
		var along := flat.dot(d["dir"])
		if along < d["back"] or along > d["length"]:
			return false
		return (flat - d["dir"] * along).length() <= d["half_width"]
	return flat.length() >= d["r_in"] and flat.length() <= d["r_out"]


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, Telegraph.ground_under(_ctx.terrain, p) + 0.5, p.z)


# Compares the published geometry with the telegraph's own hit test on points inside,
# on the edge and outside the shape.
func _agree(d: Dictionary, tele: Node3D) -> bool:
	var points: Array = []
	if d["form"] == "lane":
		var side: Vector3 = d["dir"].cross(Vector3.UP)
		for f in FRACTIONS:
			var on: Vector3 = d["centre"] + d["dir"] * d["length"] * f
			points.append(on)
			points.append(on + side * d["half_width"] * 0.95)
			points.append(on + side * d["half_width"] * 1.05)
		points.append(d["centre"] - d["dir"] * 0.5)
		points.append(d["centre"] + d["dir"] * (d["length"] + 0.5))
	else:
		for f in FRACTIONS:
			points.append(d["centre"] + Vector3.RIGHT * d["r_out"] * f)
		points.append(d["centre"] + Vector3.RIGHT * d["r_out"] * 1.05)
	for p in points:
		var q := _ground(p)
		if _inside(d, q) != tele.contains(q):
			return false
	return true


func _sample_chaser(unit: Node) -> void:
	var tele = unit.telegraph()
	var facts: Dictionary = unit.attack_facts() if unit.has_method("attack_facts") else {}
	if tele == null or facts.is_empty():
		return
	for f in FRACTIONS:
		var key := "sample%s" % f
		if not _sampled.has(key) and tele.progress >= f:
			var d: Dictionary = facts["geometry"]
			var same: bool = d == tele.descriptor() and absf(float(facts["progress"]) - tele.progress) < 0.0001
			_sampled[key] = same and _agree(d, tele)
			_sampled[key + "d"] = "progress %.3f, geometry equal %s, hit test agrees %s" % [tele.progress, same, _agree(d, tele)]


func _judge() -> void:
	match _stage:
		0:
			_judge_chaser_pair()
		1:
			var ph := _phases(0)
			_report("chaser_knock_cancels", ph == ["windup", "cancelled"],
				"a knocked wind-up publishes %s" % [ph])
		2:
			_report("chaser_kill_cancels", _phases(0) == ["windup", "cancelled"],
				"a killed wind-up publishes %s" % [_phases(0)])
		3:
			_judge_lobber()
		4:
			_report("lobber_kill_cancels", _phases(0) == ["windup", "cancelled"],
				"a killed lobber wind-up publishes %s" % [_phases(0)])
		5:
			var facts: Array = _log[0]
			var ph := _phases(0)
			_report("counter_phases", ph == ["windup", "strike", "recover"], "the mag trapper publishes %s" % [ph])
			_report("counter_row", facts.size() > 0 and facts[0]["row"] == "E05", "row %s" % [facts[0]["row"] if facts.size() > 0 else "none"])
			_judge_warning("counter_warning", facts, TelegraphRecord.window_of("mag_trapper").startup)
		7:
			_judge_damage()
		8:
			_judge_warning("chaser_fast_ball_warning", _log[0], TelegraphRecord.window_of("chaser").startup)
		6:
			_report("counter_cancel", _phases(0) == ["windup", "cancelled"], "a knocked counter wind-up publishes %s" % [_phases(0)])


func _judge_chaser_pair() -> void:
	for i in 2:
		var facts: Array = _log[i]
		_report("chaser%d_phases" % i, _phases(i) == ["windup", "strike", "recover"], "phases %s" % [_phases(i)])
		_report("chaser%d_row" % i, facts.size() > 0 and facts[0]["row"] == "E01" and facts[0]["owner"] == "chaser",
			"row %s" % [facts[0]["row"] if facts.size() > 0 else "none"])
		var ids := {}
		for f in facts:
			ids[f["instance"]] = true
		_report("chaser%d_one_instance" % i, ids.size() == 1, "one instance across the attack: %s" % [ids.keys()])
		# The pair lunges at a ball that stands, which is warned for longer than the written lunge.
		var written: float = TelegraphRecord.window_of("chaser").startup
		_report("chaser%d_warned_longer" % i, Chaser.PATIENT_WINDUP >= written, "%.2f s, written %.2f s" % [Chaser.PATIENT_WINDUP, written])
		_judge_warning("chaser%d_warning" % i, facts, Chaser.PATIENT_WINDUP - (0.1 if "--plant-late-strike" in OS.get_cmdline_user_args() else 0.0))
	_report("chaser_lane", _lane == {"length": Chaser.LUNGE_LENGTH, "width": Chaser.LUNGE_WIDTH}, "the lane is %s" % _lane)
	var a: Array = _log[0]
	var b: Array = _log[1]
	_report("distinct_ids", a.size() > 0 and b.size() > 0 and a[0]["instance"] != b[0]["instance"],
		"two lunges got instances %s and %s" % [a[0]["instance"] if a.size() > 0 else "none", b[0]["instance"] if b.size() > 0 else "none"])
	_report("overlap", _max_open >= 2, "%d attacks open at once" % _max_open)
	var unique := {}
	var windups := 0
	for entry in _all_ids:
		if entry[2] == "windup":
			windups += 1
			unique[entry[1]] = true
	_report("ids_unique", windups >= 2 and unique.size() == windups, "%d wind-ups, %d distinct instances" % [windups, unique.size()])
	for f in FRACTIONS:
		var key := "sample%s" % f
		_report("geometry_%d" % int(f * 100.0), _sampled.get(key, false), String(_sampled.get(key + "d", "never sampled")))
	var strike: Dictionary = a[1] if a.size() > 1 else {}
	_report("strike_live", strike.get("progress", 0.0) >= 1.0 and strike.get("geometry", {}).get("live", false),
		"strike carries progress %s and live %s" % [strike.get("progress", "none"), strike.get("geometry", {}).get("live", "none")])


func _judge_lobber() -> void:
	var facts: Array = _log[0]
	_report("lobber_phases", _phases(0) == ["windup", "strike", "recover"], "phases %s" % [_phases(0)])
	if facts.size() < 3:
		return
	_report("lobber_row", facts[0]["row"] == "E02" and facts[0]["owner"] == "lobber", "row %s" % facts[0]["row"])
	_report("lobber_uncommitted", facts[0]["committed"] == false and facts[0]["geometry"].is_empty() and facts[0]["progress"] > 0.0,
		"wind-up aim uncommitted: committed %s, geometry %s, progress %.3f" % [facts[0]["committed"], facts[0]["geometry"], facts[0]["progress"]])
	var strike: Dictionary = facts[1]
	var ring: Dictionary = _shell.get("descriptor", {})
	_report("lobber_strike_committed", strike["committed"] == true and not ring.is_empty() and strike["geometry"] == ring,
		"strike committed %s with geometry equal to the shell telegraph's descriptor: %s" % [strike["committed"], strike["geometry"] == ring])
	_report("lobber_strike_form", ring.get("form", "") == "radial" and is_equal_approx(float(ring.get("r_out", 0.0)), 3.6),
		"the ring is the shell's blast ring: %s r_out %s" % [ring.get("form", "none"), ring.get("r_out", "none")])
	_report("lobber_hit_test", _shell.get("agree", false), "published ring agrees with the shell telegraph's hit test at 0, 50, 98, 102 and 150 percent of radius")
	_report("lobber_recover_committed", facts[2]["committed"] == true and facts[2]["geometry"] == ring, "recover keeps the committed ring")
	_report("lobber_progress_is_charge", _charge_ticks >= 5 and _charge_bad.is_empty(),
		"wind-up progress equals the public charge on %d ticks %s" % [_charge_ticks, _charge_bad.slice(0, 3)])
	_report("lobber_charge_climbs", not _charge_fell and _charge_last >= 0.95,
		"the charge never falls back (%s) and stands at %.2f before the shot" % [not _charge_fell, _charge_last])
	_judge_warning("lobber_warning", facts, Lobber.TELEGRAPH)
	_report("lobber_instance", facts[0]["instance"] == facts[1]["instance"] and facts[1]["instance"] == facts[2]["instance"], "one instance")


func _judge_damage() -> void:
	_report("chaser_damage", _hits.size() == 1 and is_equal_approx(_hits[0][0], 9.0) and is_equal_approx(Chaser.DAMAGE, 9.0),
		"a landed lunge emits hit_player %s (base: one hit of 9.0)" % [_hits])


func _verify_b2_b3_facts() -> void:
	_game.run.heal(_game.run.max_hp)
	var EnemyClipsScript := preload("res://src/presentation/enemy_clips.gd")
	var MinibossScript := preload("res://src/combat/miniboss.gd")
	var WardenScript := preload("res://src/combat/warden.gd")
	var WardenLookScript := preload("res://src/combat/warden_look.gd")
	var WardenKitScript := preload("res://src/combat/warden_kit.gd")
	var Roster := preload("res://src/combat/roster.gd")
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var before_clips := EnemyClipsScript.headless
	EnemyClipsScript.headless = true
	# 1. Miniboss single bone owner + attack_phase across slam, charge, and phase cancel
	var boss = _ctx.spawner.spawn_enemy("miniboss", _ball + Vector3(0.0, 0.0, 8.0))
	boss.hp = 100000.0
	var boss_events := []
	boss.attack_phase.connect(func(f: Dictionary): boss_events.append(f))
	await physics_frame
	await physics_frame
	boss.set_physics_process(false)
	var rig: Skeleton3D = boss.pose_rig()
	var fist_l := rig.find_bone("MinibossFistLeft") if rig != null else -1
	var body_bone := rig.find_bone("MinibossBody") if rig != null else -1
	var clips_driver: Node = boss.seated_clips()
	var owns_ok: bool = clips_driver != null and fist_l >= 0 and body_bone >= 0 \
		and clips_driver.owns_bone(rig, fist_l) and not clips_driver.owns_bone(rig, body_bone)
	if owns_ok:
		var marker := Vector3(7.5, -2.5, 1.25)
		rig.set_bone_pose_position(fist_l, marker)
		boss._physics_process(0.0)
		owns_ok = rig.get_bone_pose_position(fist_l).is_equal_approx(marker)
	_report("b2_miniboss_bone_owner", owns_ok, "EnemyClips owns MinibossFistLeft without _model_pose overwrite")
	boss_events.clear()
	for _i in 600:
		_game.player.reset_to(_ball)
		boss._physics_process(dt)
		if boss_events.size() >= 3 and String(boss_events[2]["phase"]) == "recover":
			break
	var slam_phases := boss_events.slice(0, 3).map(func(f): return String(f["phase"]))
	_report("b2_miniboss_slam_facts", slam_phases == ["windup", "strike", "recover"] and boss_events[0]["row"] == "E03",
		"slam phases=%s row=%s" % [slam_phases, boss_events[0]["row"] if not boss_events.is_empty() else ""])
	boss_events.clear()
	for _i in 600:
		_game.player.reset_to(_ball)
		boss._physics_process(dt)
		if not boss_events.is_empty():
			break
	boss.enter_phase(2)
	var cancel_phases := boss_events.map(func(f): return String(f["phase"]))
	_report("b2_miniboss_cancel_facts", cancel_phases == ["windup", "cancelled"] and boss_events[0]["row"] == "E04",
		"charge cancel=%s" % [cancel_phases])
	boss.free()
	EnemyClipsScript.headless = before_clips
	# 2. Rogue attack_phase sync (windup -> strike -> recover, and cancel on phase turn)
	var rogue = _ctx.spawner.spawn_enemy("rogue_crane", _ball + Vector3(0.0, 0.0, 10.0))
	rogue.hp = 100000.0
	var rogue_events := []
	rogue.attack_phase.connect(func(f: Dictionary): rogue_events.append(f))
	rogue.set_physics_process(false)
	for _i in 600:
		_game.player.reset_to(_ball)
		rogue._physics_process(dt)
		if rogue_events.size() >= 3 and String(rogue_events[2]["phase"]) == "recover":
			break
	var r_phases := rogue_events.slice(0, 3).map(func(f): return String(f["phase"]))
	_report("b2_rogue_phases", r_phases == ["windup", "strike", "recover"] and rogue_events[0]["owner"] == "rogue_crane",
		"rogue_crane phases=%s row=%s" % [r_phases, rogue_events[0]["row"] if not rogue_events.is_empty() else ""])
	rogue_events.clear()
	for _i in 600:
		_game.player.reset_to(_ball)
		rogue._physics_process(dt)
		if not rogue_events.is_empty():
			break
	rogue.enter_phase(2)
	_report("b2_rogue_cancel", rogue_events.map(func(f): return String(f["phase"])) == ["windup", "cancelled"],
		"rogue cancel=%s" % [rogue_events.map(func(f): return String(f["phase"]))])
	rogue.free()
	# 3. swarm_remnant E17 dive facts (no longer in FACTS_UNMAPPED)
	var drone = _ctx.spawner.spawn_enemy("swarm_remnant", _ball + Vector3(0.0, 0.0, 12.0))
	var swarm = drone.swarm
	var swarm_events := []
	for m in swarm.alive():
		m.set_physics_process(false)
	var lead = swarm.lead()
	lead.attack_phase.connect(func(f: Dictionary): swarm_events.append(f))
	for _i in 900:
		_game.player.reset_to(_ball)
		await physics_frame
		swarm.step(dt, _ball, 0.0)
		if swarm.state == swarm.State.DIVING:
			break
	for m in swarm.alive():
		m._notification(Node.NOTIFICATION_PHYSICS_PROCESS)
	swarm.end_dive()
	var s_phases := swarm_events.map(func(f): return String(f["phase"]))
	_report("b3_swarm_remnant_facts", s_phases == ["windup", "strike", "recover"] and swarm_events[0]["row"] == "E17",
		"swarm_remnant phases=%s row=%s" % [s_phases, swarm_events[0]["row"] if not swarm_events.is_empty() else ""])
	for m in swarm.alive():
		m.free()
	# 4. Warden W01..W07 attack_phase + shutter progress sync
	var warden = _ctx.spawner.spawn_enemy("warden", _ball)
	# A park's Warden stands at its own place, so the ball goes to it.
	_ball = _ctx.terrain.drop_point(warden.global_position.x, warden.global_position.z + BY_WARDEN_M, 1.05)
	warden.set_physics_process(false)
	var w_events := []
	warden.attack_phase.connect(func(f: Dictionary): w_events.append(f))
	warden.family = Roster.SWARM
	var look = warden.look_node()
	var kit = warden.kit_node()
	var saw_half := false
	var look_ok := false
	var kit_ok := false
	for _i in 1200:
		_game.player.reset_to(_ball)
		warden._physics_process(dt)
		var frac := float(warden.charge_fraction())
		if frac > 0.35 and not saw_half:
			saw_half = true
			look.update(0.01)
			kit.update(0.01)
			var look_deg := float(look.phase_visual_state()["shutter_deg"])
			var kit_deg := float(kit.phase_visual_state()["shutter_deg"])
			var expected_look := lerpf(float(WardenLookScript.PHASE_SHUTTER_DEG[int(look.phase_visual_state()["phase"]) - 1]), WardenLookScript.STAGGER_SHUTTER_DEG, frac)
			var expected_kit := lerpf(float(WardenKitScript.PHASE_SHUTTER_DEG[int(kit.phase_visual_state()["phase"]) - 1]), WardenKitScript.OPEN_SHUTTER_DEG, frac)
			look_ok = is_equal_approx(look_deg, expected_look)
			kit_ok = is_equal_approx(kit_deg, expected_kit)
		if warden.pulses >= 1:
			break
	var w2_rows := w_events.map(func(f): return "%s:%s" % [f["row"], f["phase"]])
	_report("b3_warden_w02_pulse", w2_rows == ["W02:windup", "W02:strike", "W02:recover"], "W02=%s" % [w2_rows])
	_report("b3_warden_shutter_sync", saw_half and look_ok and kit_ok, "saw_half=%s look_ok=%s kit_ok=%s" % [saw_half, look_ok, kit_ok])
	# Verify W06 (choir adaptation) + windup cancel on stagger
	w_events.clear()
	warden.variant = "choir"
	warden.family = Roster.MIND
	warden.advance_choir_clock(WardenScript.ADAPT_CYCLE)
	warden._physics_process(dt)
	var w6_rows := w_events.map(func(f): return "%s:%s" % [f["row"], f["phase"]])
	var turns := w_events.filter(func(f): return f.row == "W06")
	_report("b3_warden_w06_choir", w6_rows.has("W06:strike") and w6_rows.has("W06:recover")
		and turns.size() == 2 and turns[0].instance == turns[1].instance, "W06=%s" % [turns])
	# The Warden that hangs on the park's dam sends no pulse of its own, so no W07 crater either: warden_reactor_test
	# has that row, on a Warden that stands free.
	w_events.clear()
	warden.variant = ""
	warden.family = Roster.REACTOR
	var pulses_before := int(warden.pulses)
	for _i in 1200:
		_game.player.reset_to(_ball)
		warden._physics_process(dt)
	_report("b3_warden_on_the_dam_sends_no_pulse", warden.mounting == "dam_face" and warden.pulses == pulses_before and w_events.is_empty(),
		"on %s, %d pulses, facts %s" % [warden.mounting, warden.pulses - pulses_before, w_events])
	warden.family = Roster.SWARM
	w_events.clear()
	for _i in 1200:
		_game.player.reset_to(_ball)
		warden._physics_process(dt)
		if warden.charge_fraction() > 0.1:
			break
	# The way every park's machine opens its Warden.
	warden.open_guard(1.0)
	var w_cancel := w_events.map(func(f): return String(f["phase"]))
	_report("b3_warden_stagger_cancel", w_cancel == ["windup", "cancelled"], "W02 cancel=%s" % [w_cancel])
	warden.free()
	# 5. B10 TelegraphRecord timing authority + AttackBudget spatial query compatibility
	var win: Dictionary = TelegraphRecord.window_of("chaser")
	var s_start: Dictionary = TelegraphRecord.sample_window(0.3, win["startup"], win["active"], win["recovery"])
	var s_active: Dictionary = TelegraphRecord.sample_window(0.77, win["startup"], win["active"], win["recovery"])
	var s_rec: Dictionary = TelegraphRecord.sample_window(1.315, win["startup"], win["active"], win["recovery"])
	var record_ok: bool = win["id"] == "E01" and is_equal_approx(float(win["startup"]), 0.6) \
		and is_equal_approx(float(win["active"]), 0.34) and is_equal_approx(float(win["recovery"]), TelegraphRecord.RECOVERY) \
		and s_start["phase"] == TelegraphRecord.PHASE_STARTUP and is_equal_approx(float(s_start["progress"]), 0.5) \
		and s_active["phase"] == TelegraphRecord.PHASE_ACTIVE and is_equal_approx(float(s_active["progress"]), 0.5) \
		and s_rec["phase"] == TelegraphRecord.PHASE_RECOVERY and is_equal_approx(float(s_rec["progress"]), 0.5) \
		and is_equal_approx(TelegraphRecord.remaining_seconds(0.6, 0.25), 0.45) \
		and TelegraphRecord.snap_frames(0.6) == 18
	_report("b10_telegraph_record_windows", record_ok, "E01 window=%s start=%s active=%s rec=%s" % [win, s_start, s_active, s_rec])
	AttackBudget.clear_spatial_query()
	var probed := []
	AttackBudget.set_spatial_query(func(at: Vector3, r: float, grp: String) -> Array:
		probed.append([at, r, grp])
		return ["spatial_ok"])
	var nearby: Array = AttackBudget.nearby_units(_ball, 12.0, self, "enemy")
	AttackBudget.clear_spatial_query()
	_report("w1_attack_budget_spatial_hook", nearby == ["spatial_ok"] and probed.size() == 1, "nearby=%s" % [nearby])
	_report("target_survived", _game.flow.in_play() and _game.run.alive(), "player hp %.1f" % _game.run.hp)
	var ok := _failures == 0
	print("attack_facts_enemy_test: %s" % ("PASS" if ok else "FAIL (%d)" % _failures))
	_game.free()
	quit(0 if ok else 1)


func _finish() -> bool:
	_stage = LAST_STAGE + 2
	_verify_b2_b3_facts.call_deferred()
	return false
