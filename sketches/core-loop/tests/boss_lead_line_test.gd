extends SceneTree
# smoke: timeout=300s

const Game := preload("res://src/game.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const SpeedTier := preload("res://src/core/speed_tier.gd")

const SEED := 4417
const TRIALS := 20
const SWERVE_SEEDS := [4417, 5113, 6029, 7211]
const SWERVE_TRIALS := 100
const CRUISE := 14.0
const DT := 1.0 / 90.0
const PRE_ROLL := 1.4
const ARC_DEG := 30.0
const REACT_S := 0.25
const SWERVE_RATE := 2.4
const STRAIGHT_SHARE := 0.8
const POST_S := 6.0
const GEOMETRY := ["centre", "dir", "back", "length", "half_width", "r_in", "r_out", "a0", "a1"]
const STAGE_Y := 2000.0
const STAGE_HALF := 200.0
const SWERVE_30_MAX := {
	"Brindle's charge": 0.25,
	"Brindle's hook turn": 0.0,
	"the gate crane's sweep": 0.15,
	"the gate crane's sweep, phase 2": 0.25,
	"the miniboss's charge": 0.25,
	"the miniboss's charge, phase 2": 0.0,
	"the miniboss's cued charge": 0.0,
	"the miniboss's slam, phase 2": 1.0,
}


class Roller extends RefCounted:
	var at := Vector3.ZERO
	var v := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(v.x, 0.0, v.z)


class FlatTerrain extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return STAGE_Y


var _game
var _failures := 0
var _checks := 0
var _rng := RandomNumberGenerator.new()
var _hits := 0
var _hits_outside := 0
var _roller := Roller.new()
var _drawn := {}
var _pre_pace := 1.0
var _pace := 1.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _report(label: String, ok: bool, detail: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _run() -> void:
	_game.ctx.calm = true
	await _hit_stop_check()
	_fast_ball_check()
	var stage := await _stage()
	for variant in _enemy_variants("rogue_crane"):
		_variant(variant)
	_enemy_scenarios("rogue_crane")
	stage.queue_free()
	_finish("boss_lead_line_test", 34)


func _finish(test: String, checks: int) -> void:
	PackPressure.lead_plant = ""
	if _checks != checks:
		_failures += 1
		print("%s ran %d checks, not the %d it holds" % [test, _checks, checks])
	print("%s: %s" % [test, "PASS" if _failures == 0 else "FAIL (%d)" % _failures])
	quit(0 if _failures == 0 else 1)


func _stage() -> StaticBody3D:
	var stage := _box(Vector3(0.0, STAGE_Y - 1.0, 0.0), Vector3(STAGE_HALF * 2.0, 2.0, STAGE_HALF * 2.0))
	await physics_frame
	await physics_frame
	return stage


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


func _line(from: Vector3, reach_min: float, reach_max: float, land_time: Callable) -> Dictionary:
	var d := _rng.randf_range(reach_min, reach_max)
	var base := _rng.randf_range(-PI, PI)
	var cross := deg_to_rad(_rng.randf_range(30.0, 150.0)) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var land := Vector3(from.x, 0.0, from.z) + Vector3(cos(base), 0.0, sin(base)) * d
	var heading := base + cross
	var t: float = land_time.call(d)
	var dir := Vector3(cos(heading), 0.0, sin(heading))
	return {"land": land, "heading": heading, "at0": land - dir * CRUISE * _pace * t, "turn_sign": -signf(cross), "t": t, "deg": ARC_DEG,
		"pre_speed": CRUISE * _pre_pace, "speed": CRUISE * _pace}


func _rate(case: String, line: Dictionary, tell: float, t: float) -> float:
	var s: float = line["turn_sign"]
	match case:
		"arc":
			return s * deg_to_rad(ARC_DEG) / tell if t < tell else 0.0
		"swerve":
			var end: float = REACT_S + deg_to_rad(line["deg"]) / SWERVE_RATE
			return s * SWERVE_RATE if t >= REACT_S and t < end else 0.0
	return 0.0


func _path(case: String, line: Dictionary, tell: float, y: Callable) -> Array:
	var pre := int(round(PRE_ROLL / DT))
	var post := int(round(POST_S / DT))
	var out := []
	out.resize(pre + post + 1)
	if case == "stop":
		var rest: Vector3 = line["land"]
		for i in out.size():
			out[i] = [Vector3(rest.x, y.call(rest), rest.z), Vector3.ZERO]
		return out
	var speed: float = line.get("speed", CRUISE)
	var pre_speed: float = line.get("pre_speed", CRUISE)
	var at: Vector3 = line["at0"]
	var h: float = line["heading"]
	out[pre] = [at, Vector3(cos(h), 0.0, sin(h)) * speed]
	for k in range(1, pre + 1):
		h -= _rate(case, line, tell, -k * DT) * DT
		at -= Vector3(cos(h), 0.0, sin(h)) * pre_speed * DT
		out[pre - k] = [at, Vector3(cos(h), 0.0, sin(h)) * pre_speed]
	at = line["at0"]
	h = line["heading"]
	var stop_after: float = line.get("stop_after", INF)
	for k in range(1, post + 1):
		h += _rate(case, line, tell, (k - 1) * DT) * DT
		var rolling: bool = k * DT <= stop_after
		if rolling:
			at += Vector3(cos(h), 0.0, sin(h)) * speed * DT
		out[pre + k] = [at, Vector3(cos(h), 0.0, sin(h)) * speed if rolling else Vector3.ZERO]
	for i in out.size():
		var p: Vector3 = out[i][0]
		out[i][0] = Vector3(p.x, y.call(p), p.z)
	return out


func _feed(path: Array, first: int, last: int) -> void:
	for i in range(first, last):
		PackPressure.observe_tick(path[i][1], DT, CRUISE, i == 0)


func _geometry(d: Dictionary) -> Dictionary:
	var g := {}
	for key in GEOMETRY:
		if d.has(key):
			g[key] = d[key]
	return g


func _inside(d: Dictionary, p: Vector3) -> bool:
	var c: Vector3 = d["centre"]
	var flat := Vector3(p.x - c.x, 0.0, p.z - c.z)
	if d.get("form", "") == "lane":
		var dir: Vector3 = d["dir"]
		var along := flat.dot(dir)
		var lateral := (flat - dir * along).length()
		return along >= -float(d.get("back", 0.0)) - 0.01 and along <= float(d["length"]) + 0.01 and lateral <= float(d["half_width"]) + 0.01
	return flat.length() <= float(d["r_out"]) + 0.01


func _on_ball(d: Dictionary, ball: Vector3) -> bool:
	var c: Vector3 = d["centre"]
	var flat := Vector3(ball.x - c.x, 0.0, ball.z - c.z)
	if d.get("form", "") == "lane":
		return flat.length() < 0.5 or flat.normalized().dot(d["dir"]) > 0.9999
	return flat.length() < 0.05


func _judge(v: Dictionary, shares: Dictionary, tells: Array, moved: int, outside: int, unled: int) -> void:
	var name: String = v["name"]
	var tell: float = tells.min()
	_report(name + " tells at least the floor", tell >= ChallengeDials.TELL_FLOOR - 0.0001,
		"tell %.2f s (floor %.2f)" % [tell, ChallengeDials.TELL_FLOOR])
	if tell >= PackPressure.LEAD_TELL_FULL:
		_report(name + " meets a straight line", shares["straight"] >= STRAIGHT_SHARE,
			"%d of %d straight balls hit (at least %d%%)" % [roundi(shares["straight"] * TRIALS), TRIALS, roundi(STRAIGHT_SHARE * 100)])
		_report(name + " without the lead misses it (plant)", shares["straight_none"] < STRAIGHT_SHARE,
			"%d of %d hit with lead_plant none (the check must fall under %d%%)" % [roundi(shares["straight_none"] * TRIALS), TRIALS, roundi(STRAIGHT_SHARE * 100)])
		_report(name + " with a full lead for a turning ball hits it (plant)", shares["arc_full"] > 0.0,
			"%d of %d hit with lead_plant full (the turning check must fail)" % [roundi(shares["arc_full"] * TRIALS), TRIALS])
	elif tell <= PackPressure.LEAD_TELL_NONE + 0.0001:
		_report(name + " lays every mark on the ball (no lead on a cued tell)", unled == TRIALS,
			"%d of %d straight-line marks drawn on the ball; %d of %d hit" % [unled, TRIALS, roundi(shares["straight"] * TRIALS), TRIALS])
	else:
		print("[%s: part lead at a %.2f s tell (report)] %d of %d straight balls hit, %d of %d without the lead"
			% [name, tell, roundi(shares["straight"] * TRIALS), TRIALS, roundi(shares["straight_none"] * TRIALS), TRIALS])
	_report(name + " never leads a ball turning %d degrees in the tell" % ARC_DEG, shares["arc"] == 0.0,
		"%d of %d turning balls hit" % [roundi(shares["arc"] * TRIALS), TRIALS])
	_report(name + " still hits a stopped ball", shares["stop"] == 1.0, "%d of %d stopped balls hit" % [roundi(shares["stop"] * TRIALS), TRIALS])
	_report(name + " lands on the geometry it drew", moved == 0 and outside == 0,
		"%d trials whose drawn geometry moved after the commit, %d hits outside it" % [moved, outside])
	var s30: float = shares["swerve30"]
	var s45: float = shares["swerve45"]
	var detail := "after a 30 degree outward turn %.2f s into a %.2f s tell %d of %d hit; after 45 degrees %d of %d" % [
		REACT_S, tell, roundi(s30 * SWERVE_TRIALS), SWERVE_TRIALS, roundi(s45 * SWERVE_TRIALS), SWERVE_TRIALS]
	if name == "the miniboss's slam, phase 2":
		_report(name + " is escaped by a 45 degree turn made by the middle of its tell", 1.0 - s45 >= 0.9 - 0.0001,
			"%d of %d balls that turned 45 degrees %.2f s into the %.2f s tell escaped (at least 90)" % [roundi((1.0 - s45) * SWERVE_TRIALS), SWERVE_TRIALS, REACT_S, tell])
	print("[%s: the stage's own reading (lead_plant none)] after 30 degrees %d of %d hit, after 45 degrees %d of %d (with the lead: %d and %d)"
		% [name, roundi(shares["swerve30_none"] * SWERVE_TRIALS), SWERVE_TRIALS, roundi(shares["swerve45_none"] * SWERVE_TRIALS), SWERVE_TRIALS,
			roundi(s30 * SWERVE_TRIALS), roundi(s45 * SWERVE_TRIALS)])
	var ceiling: float = SWERVE_30_MAX.get(name, 0.0)
	_report(name + " catches at most %d%% of balls that turn 30 degrees after the commit" % roundi(ceiling * 100), s30 <= ceiling + 0.0001, detail)


func _cases(v: Dictionary, trial: Callable, line_for: Callable) -> void:
	var shares := {}
	var tells := []
	var moved := 0
	var outside := 0
	var unled := 0
	for case in ["straight", "straight_none", "arc", "arc_full", "stop"]:
		_rng.seed = SEED
		PackPressure.lead_plant = "none" if case == "straight_none" else ("full" if case == "arc_full" else "")
		var hit := 0
		for i in TRIALS:
			var line: Dictionary = line_for.call()
			var r: Dictionary = trial.call(case.trim_suffix("_none").trim_suffix("_full"), line)
			hit += 1 if r["hit"] else 0
			moved += r["moved"]
			outside += r["outside"]
			tells.append(r["tell"])
			if case == "straight" and r["unled"]:
				unled += 1
		shares[case] = float(hit) / TRIALS
	PackPressure.lead_plant = ""
	for deg in [30.0, 45.0]:
		var hit := 0
		for s in SWERVE_SEEDS:
			_rng.seed = s
			for i in SWERVE_TRIALS / SWERVE_SEEDS.size():
				var line: Dictionary = line_for.call()
				line["deg"] = deg
				var r: Dictionary = trial.call("swerve", line)
				hit += 1 if r["hit"] else 0
				moved += r["moved"]
				outside += r["outside"]
		shares["swerve%d" % int(deg)] = float(hit) / SWERVE_TRIALS
	PackPressure.lead_plant = "none"
	for deg in [30.0, 45.0]:
		var hit := 0
		for s in SWERVE_SEEDS:
			_rng.seed = s
			for i in SWERVE_TRIALS / SWERVE_SEEDS.size():
				var line: Dictionary = line_for.call()
				line["deg"] = deg
				hit += 1 if trial.call("swerve", line)["hit"] else 0
		shares["swerve%d_none" % int(deg)] = float(hit) / SWERVE_TRIALS
	PackPressure.lead_plant = ""
	_judge(v, shares, tells, moved, outside, unled)


func _hit_stop_check() -> void:
	var held := {}
	for scale in [0.05, 1.0]:
		await physics_frame
		var turning := Vector3(CRUISE, 0.0, 0.0)
		PackPressure.observe(turning, CRUISE)
		var h := 0.0
		for i in 120:
			h += deg_to_rad(30.0) * DT
			PackPressure.observe_tick(Vector3(cos(h), 0.0, sin(h)) * CRUISE, DT, CRUISE)
		var frozen := Vector3(cos(h), 0.0, sin(h)) * CRUISE
		Engine.time_scale = scale
		for i in 110:
			await physics_frame
			PackPressure.observe(frozen, CRUISE)
		Engine.time_scale = 1.0
		_roller.at = Vector3.ZERO
		_roller.v = frozen
		held[scale] = PackPressure.lead_aim(_roller, Vector3(-20.0, 0.0, 0.0), 1.4) != _roller.at
	_report("a hit stop does not make a turning ball look steady", not held[0.05] and held[1.0],
		"led after 110 hit-stop ticks %s (must be false); led after 110 full-speed ticks %s (control, must be true)" % [held[0.05], held[1.0]])


func _fast_ball_check() -> void:
	var speed: float = SpeedTier.MULTIPLES[SpeedTier.BLAZING] * CRUISE + 1.0
	var v := Vector3(0.0, 0.0, speed)
	for i in 120:
		PackPressure.observe_tick(v, DT, CRUISE, i == 0)
	_roller.at = Vector3.ZERO
	_roller.v = v
	var lane := PackPressure.lead_aim(_roller, Vector3(-20.0, 0.0, 0.0), 1.4, Rules.CHARGE_SPEED, 8.5)
	var ring := PackPressure.lead_aim(_roller, Vector3(-20.0, 0.0, 0.0), 1.4)
	_report("a ball faster than a charge is not led by it", lane == _roller.at and ring != _roller.at,
		"a %.1f m/s ball (BLAZING is %.1f, the charge %.0f): the charge aims %.1f m from it, a ring %.1f m"
			% [speed, SpeedTier.MULTIPLES[SpeedTier.BLAZING] * CRUISE, Rules.CHARGE_SPEED, lane.distance_to(_roller.at), ring.distance_to(_roller.at)])


func _enemy_variants(kind: String) -> Array:
	return [
		{"name": "the gate crane's sweep", "kind": "rogue_crane", "attack": 0, "lane": true, "phase": 1},
		{"name": "the gate crane's sweep, phase 2", "kind": "rogue_crane", "attack": 0, "lane": true, "phase": 2},
		{"name": "the gate crane's drop", "kind": "rogue_crane", "attack": 1, "lane": false, "phase": 1},
		{"name": "the gate crane's drop, phase 2", "kind": "rogue_crane", "attack": 1, "lane": false, "phase": 2},
		{"name": "the miniboss's slam", "kind": "miniboss", "attack": 0, "lane": false, "phase": 1},
		{"name": "the miniboss's slam, phase 2", "kind": "miniboss", "attack": 0, "lane": false, "phase": 2},
		{"name": "the miniboss's charge", "kind": "miniboss", "attack": 1, "lane": true, "phase": 1},
		{"name": "the miniboss's charge, phase 2", "kind": "miniboss", "attack": 1, "lane": true, "phase": 2},
		{"name": "the miniboss's cued charge", "kind": "miniboss", "attack": 1, "lane": true, "phase": 2, "cued": true},
	].filter(func(v: Dictionary) -> bool: return v["kind"] == kind)


func _spawn(v: Dictionary):
	var from := _origin(v)
	var enemy = _game.ctx.spawner.spawn_enemy(v["kind"], from)
	enemy.set_physics_process(false)
	enemy.terrain = FlatTerrain.new()
	enemy.target = _roller
	enemy.live = func(): return true
	enemy.hit_player.connect(_on_hit)
	if v["phase"] >= 2:
		enemy.enter_phase(2)
	return enemy


func _origin(v: Dictionary) -> Vector3:
	var half: float = Miniboss.HALF_HEIGHT if v["kind"] == "miniboss" else float(Rogue.ROWS["rogue_crane"].half_height)
	return Vector3(0.0, STAGE_Y + half + 0.05, 0.0)


func _variant(v: Dictionary) -> void:
	var enemy = _spawn(v)
	var tell := _enemy_tell(enemy, v)
	var reach := _enemy_reach(enemy, v, tell)
	var from := _origin(v)
	_cases(v, func(case: String, line: Dictionary) -> Dictionary: return _enemy_trial(enemy, v, case, line, tell),
		func() -> Dictionary: return _line(from, reach["min"], reach["max"], reach["time"]))
	enemy.free()


func _enemy_tell(enemy, v: Dictionary) -> float:
	var rest := _origin(v) + Vector3(15.0, 0.0, 0.0)
	var still := []
	for i in 90:
		still.append([rest, Vector3.ZERO])
	_commit(enemy, v, still, still.size() - 1)
	var tell: float
	if v["kind"] == "rogue_crane":
		tell = enemy._seconds("wind") + (0.0 if v["lane"] else enemy._seconds("strike"))
	elif v["attack"] == 0:
		tell = enemy.slam_crouch + Miniboss.SLAM_LEAP
	else:
		tell = enemy.charge_brace
	enemy._clear_telegraph()
	return tell


func _commit(enemy, v: Dictionary, path: Array, at: int) -> int:
	enemy._clear_telegraph()
	enemy.global_position = _origin(v)
	enemy.velocity = Vector3.ZERO
	if v["kind"] == "rogue_crane":
		enemy._next = v["attack"]
		enemy._enter(Rogue.State.STALK)
	else:
		enemy._next_attack = v["attack"]
		enemy._enter(Miniboss.State.STALK)
	if v.get("cued", false):
		var cue := int(ceil(FightPhases.CUE_LEAD / DT))
		var k := maxi(0, at - cue)
		enemy._enter(Miniboss.State.CUE)
		while enemy.state == Miniboss.State.CUE and k < path.size():
			_roller.at = path[k][0]
			_roller.v = path[k][1]
			PackPressure.observe_tick(_roller.v, DT, CRUISE)
			enemy._physics_process(DT)
			k += 1
		return k - 1
	_roller.at = path[at][0]
	_roller.v = path[at][1]
	var to_ball: Vector3 = _roller.at - enemy.global_position
	to_ball.y = 0.0
	enemy._begin_attack(to_ball)
	return at


func _enemy_reach(enemy, v: Dictionary, tell: float) -> Dictionary:
	if not v["lane"]:
		return {"min": 8.0, "max": 30.0, "time": func(_d: float) -> float: return tell}
	if v["kind"] == "rogue_crane":
		var a: Dictionary = Rogue.ATTACKS["sweep"]
		var length: float = float(a.length) * enemy.site_scale
		var swing: float = 2.0 * length / (float(a.strike) * enemy.beat())
		return {"min": 6.0, "max": 0.8 * length, "time": func(d: float) -> float: return tell + d / swing}
	var speed := Miniboss.CHARGE_LENGTH / Miniboss.CHARGE_TIME
	return {"min": 6.0, "max": 0.8 * Miniboss.CHARGE_LENGTH, "time": func(d: float) -> float: return tell + d / speed}


func _flat_y(_p: Vector3) -> float:
	return STAGE_Y + 1.0


func _enemy_trial(enemy, v: Dictionary, case: String, line: Dictionary, tell: float) -> Dictionary:
	var path := _path(case, line, tell, _flat_y)
	var pre := int(round(PRE_ROLL / DT))
	var cue := int(ceil(FightPhases.CUE_LEAD / DT)) if v.get("cued", false) else 0
	_feed(path, 0, pre - cue)
	var at := _commit(enemy, v, path, pre)
	var shown = enemy.telegraph()
	_drawn = shown.descriptor() if shown != null else {}
	var out := {"hit": false, "moved": 0, "outside": 0, "tell": tell, "unled": not _drawn.is_empty() and _on_ball(_drawn, path[at][0])}
	var drawn := _geometry(_drawn)
	_hits = 0
	_hits_outside = 0
	var rest := {"stopped": false}
	for k in range(at + 1, path.size()):
		var tick: Array = _meet_body(rest, path[k], enemy.global_position, float(line.get("contact", 0.0)), enemy.half_height)
		_roller.at = tick[0]
		_roller.v = tick[1]
		PackPressure.observe_tick(_roller.v, DT, CRUISE)
		enemy._physics_process(DT)
		shown = enemy.telegraph()
		if shown != null and _geometry(shown.descriptor()) != drawn:
			out["moved"] = 1
		if enemy.state_name() in ["weak", "stalk", "cue"]:
			break
	_drawn = {}
	out["hit"] = _hits > 0
	out["outside"] = _hits_outside
	return out


func _meet_body(rest: Dictionary, nominal: Array, body: Vector3, contact: float, half_height: float) -> Array:
	if contact <= 0.0:
		return nominal
	var p: Vector3 = nominal[0]
	if not rest["stopped"]:
		var off := Vector3(p.x - body.x, 0.0, p.z - body.z)
		if off.length() >= contact or absf(p.y - body.y) >= half_height + Tuning.RADIUS:
			return nominal
		rest["stopped"] = true
		var away := off.normalized() if off.length() > 0.01 else Vector3.RIGHT
		rest["at"] = Vector3(body.x + away.x * contact, p.y, body.z + away.z * contact)
	return [rest["at"], Vector3.ZERO]


func _on_hit(_amount: float, _shove: Vector3) -> void:
	_hits += 1
	if not _drawn.is_empty() and not _inside(_drawn, _roller.at):
		_hits_outside += 1


func _slam_reach_checks() -> void:
	var v := {"name": "the miniboss's slam", "kind": "miniboss", "attack": 0, "lane": false, "phase": 1}
	var enemy = _spawn(v)
	var tell := _enemy_tell(enemy, v)
	var line := {"at0": Vector3(-10.0, 0.0, 12.0), "heading": 0.0, "turn_sign": 1.0, "deg": ARC_DEG, "land": Vector3(-10.0 + CRUISE * tell, 0.0, 12.0)}
	var wall_x := -10.0 + CRUISE * tell * 0.5
	var wall := _box(Vector3(wall_x, STAGE_Y + 3.0, 12.0), Vector3(1.0, 6.0, 20.0))
	await physics_frame
	await physics_frame
	var r := _slam_once(enemy, v, line, tell)
	var limit := wall_x - 0.5 - Miniboss.LEAP_CLEAR
	_report("a led slam stops short of a wall across the line", r["centre"].x <= limit + 0.01 and r["centre"].x > -10.0 + 0.5 and r["body"].x <= wall_x - 0.5,
		"wall face at x %.1f; ring centre x %.2f (at most %.2f, past the ball's %.1f); body landed at x %.2f" % [wall_x - 0.5, r["centre"].x, limit, -10.0, r["body"].x])
	wall.queue_free()
	var island := _box(Vector3(400.0, STAGE_Y - 1.0, 12.0), Vector3(16.0, 2.0, 16.0))
	await physics_frame
	await physics_frame
	var from_edge := Vector3(400.0 - 4.0, 0.0, 12.0)
	var edge_line := {"at0": from_edge, "heading": 0.0, "turn_sign": 1.0, "deg": ARC_DEG, "land": from_edge + Vector3(CRUISE * tell, 0.0, 0.0)}
	enemy.global_position = Vector3(400.0, STAGE_Y + Miniboss.HALF_HEIGHT, 4.0)
	var e := _slam_once(enemy, v, edge_line, tell, Vector3(400.0, STAGE_Y + Miniboss.HALF_HEIGHT, 4.0))
	_report("a slam led off the stage falls back to the ball", e["on_ball"],
		"the led point is %.1f m past the edge; ring centre %.2f m from the ball at the commit" % [from_edge.x + CRUISE * tell - 408.0, e["off"]])
	island.queue_free()
	enemy.free()


func _slam_once(enemy, v: Dictionary, line: Dictionary, tell: float, origin = null) -> Dictionary:
	var path := _path("straight", line, tell, _flat_y)
	var pre := int(round(PRE_ROLL / DT))
	_feed(path, 0, pre)
	_commit(enemy, v, path, pre)
	if origin != null:
		enemy.global_position = origin
	var ring = enemy.telegraph()
	var centre: Vector3 = ring.center
	var ball: Vector3 = path[pre][0]
	for k in range(pre + 1, path.size()):
		_roller.at = path[k][0]
		_roller.v = path[k][1]
		enemy._physics_process(DT)
		if enemy.state_name() in ["weak", "stalk", "cue"]:
			break
	var off := Vector2(centre.x - ball.x, centre.z - ball.z).length()
	return {"centre": centre, "body": enemy.global_position, "on_ball": off < 0.05, "off": off}


const HEAD_ON_FROM := [12.0, 16.0]
const SLAM_HEAD_ON_FROM := [6.0, 9.0]
const HEAD_ON_OFF_DEG := [0.0, 10.0, -10.0]
const PACES := [["50% of cruise", 0.5, 0.5, INF], ["80% of cruise", 0.8, 0.8, INF],
	["braking from cruise to 60% at the commit", 1.0, 0.6, INF], ["stopping dead 0.25 s after the commit", 1.0, 1.0, 0.25]]
const HEAD_ON_ASSERTED := ["the miniboss's slam", "the miniboss's charge", "Brindle's charge"]
const PACE_ASSERTED := ["the miniboss's slam", "Brindle's charge"]


func _head_on_line(from: Vector3, dist: float, off_deg: float, contact: float) -> Dictionary:
	var base := 0.7
	var at := Vector3(from.x, 0.0, from.z) + Vector3(cos(base), 0.0, sin(base)) * dist
	return {"at0": at, "heading": base + PI + deg_to_rad(off_deg), "turn_sign": 1.0, "deg": ARC_DEG, "land": at,
		"contact": contact, "pre_speed": CRUISE, "speed": CRUISE}


func _scenarios(name: String, contact: float, prepare: Callable, pace_line: Callable, hit: Callable) -> void:
	var asserted: Array = SLAM_HEAD_ON_FROM if name.begins_with("the miniboss's slam") else HEAD_ON_FROM
	for dists in ([asserted] if asserted == HEAD_ON_FROM else [asserted, HEAD_ON_FROM]):
		var head_on := {}
		var total := 0
		for plant in ["", "none"]:
			PackPressure.lead_plant = plant
			var n := 0
			total = 0
			var missed := []
			for dist in dists:
				for off in HEAD_ON_OFF_DEG:
					total += 1
					var from: Vector3 = prepare.call()
					if hit.call(_head_on_line(from, dist, off, contact)):
						n += 1
					else:
						missed.append("%d m %+d deg" % [dist, off])
			head_on[plant] = n
			if plant == "" and dists == asserted and name in HEAD_ON_ASSERTED:
				_report(name + " hits a ball rolling at it", n == total, "%d of %d head-on balls hit (from %s m); missed %s" % [n, total, dists, missed])
		print("[%s head-on from %s m, 0 and 10 degrees off, stopping against the body] %d of %d hit with the lead, %d of %d with lead_plant none (the stage)"
			% [name, dists, head_on[""], total, head_on["none"], total])
	for pace in PACES:
		_pre_pace = pace[1]
		_pace = pace[2]
		var counts := {}
		for plant in ["", "none"]:
			PackPressure.lead_plant = plant
			_rng.seed = SEED
			var n := 0
			for i in TRIALS:
				prepare.call()
				var line: Dictionary = pace_line.call()
				line["stop_after"] = pace[3]
				if hit.call(line):
					n += 1
			counts[plant] = n
		if name in PACE_ASSERTED and pace[3] == INF:
			_report("%s hits a ball %s" % [name, pace[0]], counts[""] >= int(STRAIGHT_SHARE * TRIALS),
				"%d of %d straight balls hit (at least %d%%)" % [counts[""], TRIALS, roundi(STRAIGHT_SHARE * 100)])
		print("[%s, a ball %s] %d of %d hit with the lead, %d of %d with lead_plant none (the stage)" % [name, pace[0], counts[""], TRIALS, counts["none"], TRIALS])
	PackPressure.lead_plant = ""
	_pre_pace = 1.0
	_pace = 1.0


func _enemy_scenarios(kind: String) -> void:
	for v in _enemy_variants(kind):
		var enemy = _spawn(v)
		var tell := _enemy_tell(enemy, v)
		var reach := _enemy_reach(enemy, v, tell)
		var from := _origin(v)
		var contact: float = Miniboss.BODY_CONTACT if v["kind"] == "miniboss" else enemy.radius + Tuning.RADIUS
		_scenarios(v["name"], contact, func() -> Vector3: return from,
			func() -> Dictionary: return _line(from, reach["min"], reach["max"], reach["time"]),
			func(line: Dictionary) -> bool: return _enemy_trial(enemy, v, "straight", line, tell)["hit"])
		enemy.free()
