extends SceneTree

const Game := preload("res://src/game.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const T := preload("res://tests/support/t.gd")

# Attack facts, packet 1 (DESIGN-NOTES, "Attack facts, enemies"): a mapped enemy's attack
# publishes attack_phase with a unique instance id, its ATTACK_ROWS id, its phase and the
# committed geometry and progress the telegraph draws and tests.
# - Chaser: windup, strike, recover on row E01; two overlapping lunges get two ids; the
#   published geometry equals what the telegraph tests at 25, 50 and 95 percent.
# - A knocked or killed wind-up publishes cancelled.
# - Lobber (packet 2): windup with uncommitted aim whose progress equals lobber.gd's public
#   charge on every tick and reads nothing of the muzzle glow; then strike, committed with
#   geometry equal to the shell Telegraph's own descriptor (hit test agreeing inside, on the
#   edge and outside the landing ring); then recover, on row E02; a kill in the wind-up cancels.
# - Damage: a chaser lunge that lands emits hit_player with Chaser.DAMAGE, and the chaser outlives its own blow.
# - A counter (the mag trapper) publishes the same phases from its own loop, row E05.
# - Each attack is timed alone: the turns that attackers take at a ball that lies still are switched off here
#   (attack_budget_test and the stopped ball's tests hold those).
# - Nothing about the attacks changes: TIMELINE below is captured from base 1c2f777 (md5 of the text), where
#   the same scenario ran with no facts. Wave 37 unit D2 runs chasers at 9 m/s on the dam, and wave 39 holds a
#   chaser at Chaser.SPEED for its first ENTRY_GRACE_S alive (the pocket entry stays safe), so in its 13 chase
#   ticks the stage 0 chaser runs at base pace again and the timeline equals base's. Since then a chaser goes
#   down on its haunches for Chaser's 0.3 s before its wind-up, and TIMELINE holds that crouch.

const TICK_LIMIT := 480
const OFFSET := Vector3(8.0, 0.0, 0.0)
const FRACTIONS := [0.25, 0.5, 0.95]
const TIMELINE_STAGES := [0, 1, 2, 3, 4, 5, 6]
const LAST_STAGE := 7
const TIMELINE_GOLDEN := "ad13400dd4396916de81f990e5d73642"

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
var _timeline: Array = []
var _last_state := {}
var _stage_done := false
var _acted := false
var _seen := {}
var _hits: Array = []
var _struck: Array = []
var _shell := {}
var _charge_ticks := 0
var _charge_bad: Array = []
var _glow_bad: Array = []
var _glow_ticks := 0
var _lobber_uses_machine := false
var _lobber_machine_charged := false
var _lobber_arm_peak_rad := 0.0
var _lobber_arm_rest := Quaternion.IDENTITY
var _lobber_arm_bone := -1


func _initialize() -> void:
	EnemyClips.headless = true
	_game = Game.new()
	_game.test_mode = true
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
	if _stage_done or _ticks > TICK_LIMIT:
		_judge()
		return _next_stage()
	return false


func _setup() -> void:
	_ctx = _game.ctx
	_ctx.calm = true
	var pilot: Resource = _game.flow.classes[0].duplicate()
	pilot.base_hp = 99999.0
	_game.flow.launch_from_title(pilot)
	_ctx.root.set_meta(AttackBudget.OFF_META, true)
	_ctx.events.enemy_struck.connect(func(enemy: Node3D, kind: String, force: float) -> void:
		if not _units.is_empty() and enemy == _units[0]:
			_struck.append("%s %.1f, ball at %.1f m/s, hull left %.0f" % [kind, force, _game.player.planar_velocity().length(), enemy.hp]))
	var spawn: Vector3 = _ctx.terrain.spawn_point(1)
	_ball = _ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)


func _next_stage() -> bool:
	for unit in _units:
		if is_instance_valid(unit):
			unit.queue_free()
	_units.clear()
	_stage += 1
	_ticks = 0
	_log = []
	_open.clear()
	_sampled.clear()
	_last_state.clear()
	_stage_done = false
	_acted = false
	_seen = {}
	_struck = []
	if _stage > LAST_STAGE + 1:
		return false
	if _stage > LAST_STAGE:
		return _finish()
	_game.player.reset_to(_ball)
	match _stage:
		0:
			_spawn("chaser", OFFSET)
			_spawn("chaser", Vector3(0.0, 0.0, 8.0))
		1, 2:
			_spawn("chaser", OFFSET)
		3, 4:
			_spawn("lobber", Vector3(15.0, 0.0, 0.0))
			_units[0]._clock = Lobber.CYCLE - Lobber.TELEGRAPH + 0.05
		5, 6:
			_spawn("mag_trapper", OFFSET)
			_units[0]._rest = 0.3
		7:
			_hits = []
			_spawn("chaser", OFFSET)
			_units[0].hit_player.connect(func(amount: float, shove: Vector3) -> void: _hits.append([amount, shove.snappedf(0.01)]))
	return false


func _spawn(kind: String, offset: Vector3) -> void:
	var at: Vector3 = _ball + offset
	var unit: Node3D = _ctx.spawner.spawn_enemy(kind, _ctx.terrain.drop_point(at.x, at.z, 1.8))
	_units.append(unit)
	_log.append([])
	if unit.has_signal("attack_phase"):
		unit.attack_phase.connect(_on_phase.bind(_units.size() - 1, _stage))


func _on_phase(facts: Dictionary, index: int, stage: int) -> void:
	# The last stage's machines leave the tree a moment into this one and close what they had open.
	if stage != _stage:
		return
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
	# The timeline reads only what exists on base: the enemy's own state and lane.
	if is_instance_valid(first) and first.has_method("state_name"):
		var now: String = first.state_name()
		if _last_state.get(first, "") != now:
			_last_state[first] = now
			if _stage in TIMELINE_STAGES:
				# A lunge ends on contact, which jitters by a tick between runs, so recover carries no tick.
				_timeline.append("s%d:%s:%s" % [_stage, "-" if now == "recover" and _stage == 0 else str(_ticks), now])
		var tele = first.telegraph()
		if tele != null and _stage == 0 and not _sampled.has("lane"):
			_sampled["lane"] = true
			_timeline.append("lane %s %s %.2f %.2f" % [tele.center.snappedf(0.01), tele.dir.snappedf(0.01), tele.length, tele.width])
	if is_instance_valid(first) and first.get("shots") != null and _stage == 3 and first.shots > 0 and not _sampled.has("shot"):
		_sampled["shot"] = true
		_timeline.append("s%d:%d:fired" % [_stage, _ticks])
	if _stage == 3:
		_observe_charge(first)
	var state: String = first.state_name() if first.has_method("state_name") else ""
	if state != "":
		_seen[state] = true
	# Every trigger below reads the enemy's own state, never a fact, so base runs the same worlds.
	match _stage:
		0:
			if not _acted and _units[0].telegraph() != null and _units[1].telegraph() != null:
				_acted = true
				_game.player.reset_to(_ball + Vector3(0.0, 0.0, -40.0))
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
			var lit: bool = (first.charge > 0.14 and first.machine.clip == "windup") if first.machine != null else first._muzzle_material.emission_energy_multiplier > 1.5
			if lit:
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


# Each tick of the wind-up, the fact's progress must be the lobber's public charge, and
# moving the visual glow/load away from its formula must not move the fact. On the machine
# body path, also confirm the body really enters wind-up and swings LobberArm.
func _observe_charge(lobber) -> void:
	var facts: Dictionary = lobber.attack_facts()
	if facts.is_empty() or facts["phase"] != "windup":
		return
	_charge_ticks += 1
	if not is_equal_approx(float(facts["progress"]), lobber.charge):
		_charge_bad.append("tick %d: progress %.4f vs charge %.4f" % [_ticks, facts["progress"], lobber.charge])
	# Force the visual cue off its formula and poll again in this same tick, so a fact that read the
	# glow/lamp/load would pick the forced value up; the fact must still equal the charge.
	if lobber.machine == null:
		lobber._muzzle_material.emission_energy_multiplier = 77.0
	else:
		_lobber_uses_machine = true
		var skel: Skeleton3D = lobber.machine.skeleton
		if _lobber_arm_bone < 0 and skel != null:
			_lobber_arm_bone = skel.find_bone("LobberArm")
			if _lobber_arm_bone >= 0:
				_lobber_arm_rest = skel.get_bone_pose_rotation(_lobber_arm_bone)
		if _lobber_arm_bone >= 0 and skel != null:
			var angle := _lobber_arm_rest.angle_to(skel.get_bone_pose_rotation(_lobber_arm_bone))
			_lobber_arm_peak_rad = maxf(_lobber_arm_peak_rad, angle)
		if T.plant_active("--plant-lobber-charge"):
			_lobber_arm_peak_rad = 0.0
		if lobber.machine.clip == "windup" and _lobber_arm_peak_rad > 0.25:
			_lobber_machine_charged = true
		if lobber.machine.skin != null:
			lobber.machine.skin.set_instance_shader_parameter("inst_lamp", 77.0)
		lobber.machine.show_load(0.0)
	lobber._facts_poll()
	_glow_ticks += 1
	var forced: Dictionary = lobber.attack_facts()
	if forced.is_empty() or not is_equal_approx(float(forced["progress"]), lobber.charge):
		_glow_bad.append("tick %d: progress %s vs charge %.4f" % [_ticks, forced.get("progress", "none"), lobber.charge])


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
		7:
			_judge_damage()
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
	_report("lobber_glow_independent", _glow_ticks >= 5 and _glow_bad.is_empty(),
		"the glow/lamp was forced to 77 and the fact re-polled in the same tick on %d wind-up ticks; progress still equalled the charge %s" % [_glow_ticks, _glow_bad.slice(0, 3)])
	if _lobber_uses_machine:
		_report("lobber_machine_shows_charge", _lobber_machine_charged,
			"machine body entered windup and swung LobberArm %.3f rad from rest" % _lobber_arm_peak_rad)
	var src := FileAccess.get_file_as_string("res://src/combat/enemy.gd")
	_report("lobber_no_glow_inversion", not src.contains("_muzzle") \
			and not src.contains("LOBBER_GLOW") and not src.contains("LOBBER_MIN_CHARGE"),
		"enemy.gd names neither the muzzle material nor the glow constants")
	_report("lobber_instance", facts[0]["instance"] == facts[1]["instance"] and facts[1]["instance"] == facts[2]["instance"], "one instance")


func _judge_damage() -> void:
	_report("chaser_damage", _hits.size() == 1 and is_equal_approx(_hits[0][0], 9.0) and is_equal_approx(Chaser.DAMAGE, 9.0),
		"a landed lunge emits hit_player %s (base: one hit of 9.0)" % [_hits])
	var alive: bool = is_instance_valid(_units[0]) and not _units[0].is_dead()
	_report("chaser_outlives_its_blow", alive and _seen.has("recover"), "alive %s, states %s, struck %s" % [alive, _seen.keys(), _struck])


func _verify_b2_b3_facts() -> void:
	_ctx.root.remove_meta(AttackBudget.OFF_META)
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
	var warden = _ctx.spawner.spawn_enemy("warden", _ball + Vector3(12.0, 0.0, 0.0))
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
			var expected_look := lerpf(float(WardenLookScript.PHASE_SHUTTER_DEG[0]), WardenLookScript.STAGGER_SHUTTER_DEG, frac)
			var expected_kit := lerpf(float(WardenKitScript.PHASE_SHUTTER_DEG[0]), WardenKitScript.OPEN_SHUTTER_DEG, frac)
			look_ok = is_equal_approx(look_deg, expected_look)
			kit_ok = is_equal_approx(kit_deg, expected_kit)
		if warden.pulses >= 1:
			break
	var w2_rows := w_events.map(func(f): return "%s:%s" % [f["row"], f["phase"]])
	_report("b3_warden_w02_pulse", w2_rows == ["W02:windup", "W02:strike", "W02:recover"], "W02=%s" % [w2_rows])
	_report("b3_warden_shutter_sync", saw_half and look_ok and kit_ok, "saw_half=%s look_ok=%s kit_ok=%s" % [saw_half, look_ok, kit_ok])
	# Verify W06 (choir adaptation) and W07 (caught-pulse crater) + windup cancel on stagger
	w_events.clear()
	warden.variant = "choir"
	warden.family = Roster.MIND
	warden.advance_choir_clock(WardenScript.ADAPT_CYCLE)
	warden._physics_process(dt)
	var w6_rows := w_events.map(func(f): return "%s:%s" % [f["row"], f["phase"]])
	var turns := w_events.filter(func(f): return f.row == "W06")
	_report("b3_warden_w06_choir", w6_rows.has("W06:strike") and w6_rows.has("W06:recover")
		and turns.size() == 2 and turns[0].instance == turns[1].instance, "W06=%s" % [turns])
	w_events.clear()
	warden.variant = ""
	warden.family = Roster.REACTOR
	var pulses_before := int(warden.pulses)
	for _i in 1200:
		_game.player.reset_to(_ball)
		warden._physics_process(dt)
		if warden.pulses > pulses_before:
			break
	var w7_rows := w_events.map(func(f): return "%s:%s" % [f["row"], f["phase"]])
	_report("b3_warden_w07_crater", w7_rows.has("W07:strike") and w7_rows.has("W07:recover"), "W07=%s" % [w7_rows])
	w_events.clear()
	for _i in 1200:
		_game.player.reset_to(_ball)
		warden._physics_process(dt)
		if warden.charge_fraction() > 0.1:
			break
	for _i in 10:
		_ctx.spawner.strike(warden, "ram", 400.0)
		await physics_frame
		if warden.staggered():
			break
	var w_cancel := w_events.map(func(f): return String(f["phase"]))
	_report("b3_warden_stagger_cancel", w_cancel == ["windup", "cancelled"], "W01 cancel=%s" % [w_cancel])
	warden.free()
	# 5. B10 TelegraphRecord timing authority + AttackBudget spatial query compatibility
	var TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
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
	var line := "|".join(PackedStringArray(_timeline))
	print("TIMELINE %s" % line)
	_report("timeline", line.md5_text() == TIMELINE_GOLDEN, "attack timing and lane geometry match base (md5 %s)" % line.md5_text())
	_verify_b2_b3_facts.call_deferred()
	return false
