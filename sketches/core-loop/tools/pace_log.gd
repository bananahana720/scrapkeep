extends "res://tools/bot_run.gd"

# A computer player's run, second by second: how many machines there are, how long each one lives once it is hit, what
# the run earns and what it can buy. `pace_sim.gd` is checked against these logs. One JSON object a line: "k" is the row's
# kind, "t" the seconds of the run, "s" the director's clock in this park, hp a share of full health.
#   godot --headless --fixed-fps 90 --path . --script res://tools/pace_log.gd -- --out=<dir> --policy=skipper --seeds=1
# Every blow has its own row, with what it took and whether a warning stood long enough ("told", see bot_fairness.gd).
# --hold-health=1 puts the health back to the same share after every step and writes down what the ball would have
# mended, in and out of big fights. The bot never looks at its health, so one such run answers for any size of blow and
# any speed of mending: scripts/pace-health.mjs plays the rows again.
# Takes every option of bot_run.gd. Writes pace-<seed>.ndjson next to bots.ndjson.

const RingRows := preload("res://src/core/ring_rows.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const RunState := preload("res://src/core/run_state.gd")
const STEP_TICKS := 90
const LOOK_TICKS := 9
const HELD_SHARE := 0.6
const LUMP_HP := 0.5

var _pace: FileAccess
var _tick := 0
var _machines := {}
# Every blow a machine started, by kind, and the blows a fast ball shrugged off.
var _starts := {}
var _glanced := 0
var _striking := {}
var _tally := {"kills": 0, "hits": 0, "damage": 0.0, "arrived": 0}
var _seen_cogs := 0
var _why := {}
var _run_seed := 0
var _blows: Array[Dictionary] = []
var _holds := false
var _held := -1.0
var _mended := {"calm": 0.0, "fight": 0.0}


func _physics_process(delta: float) -> bool:
	var over := super(delta)
	if _game == null or _driver == null or _game.run == null:
		return over
	if _pace == null:
		if _game.world == null or _game.world.director == null:
			return over
		_run_seed = _seeds[_index]
		_pace = FileAccess.open(_out.path_join("pace-%d.ndjson" % _run_seed), FileAccess.WRITE)
		_pace.store_line(JSON.stringify({"k": "run", "v": 1, "mode": "bot", "pilot": _driver.class_id(), "policy": _driver.policy,
			"seed": _run_seed, "table": _table(), "hz": Engine.physics_ticks_per_second}))
		_holds = _settings.get("hold-health", "0") == "1"
		_held = -1.0
		_listen(_game.events)
	_tick += 1
	_keep_health()
	_tell_blows()
	_count_starts()
	_earned()
	if _tick % LOOK_TICKS == 0:
		_look()
	if _tick % STEP_TICKS == 0:
		_second()
	return over


func _before_game_free() -> void:
	super()
	if _pace != null:
		# A run ends inside the step that held its last blow, before that step's rows are written.
		_tell_blows()
		for id in _machines:
			_note("stands", _machines[id])
		_put({"k": "end", "outcome": _driver.outcome})
		_pace.close()
		_pace = null


func _now() -> float:
	return snappedf(float(_tick) / float(Engine.physics_ticks_per_second), 0.01)


func _put(row: Dictionary) -> void:
	row["t"] = _now()
	row["stage"] = _game.run.stage
	if _game.world.director != null:
		row["s"] = snappedf(_game.world.director.stage_time, 0.1)
	_pace.store_line(JSON.stringify(row))


func _listen(events) -> void:
	events.enemy_spawned.connect(func(enemy: Node3D, kind: String) -> void: _meet(enemy, kind))
	events.enemy_struck.connect(func(enemy: Node3D, _kind: String, _force: float) -> void:
		var id := enemy.get_instance_id()
		if _machines.has(id) and _machines[id].hit < 0.0:
			_machines[id].hit = _now())
	events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int) -> void:
		_tally.kills += 1)
	events.cogs_collected.connect(func(_amount: int, _total: int) -> void: _why["pickup"] = _tick)
	events.player_hit.connect(func(amount: float, source: String) -> void:
		_tally.hits += 1
		_tally.damage += amount
		_put({"k": "hurt", "amount": snappedf(amount, 0.1), "source": source}))
	var bus: Object = events
	var _missed := bus.connect("blow_glanced", func(_from: Vector3) -> void: _glanced += 1)
	var _heard := bus.connect("player_blow", func(blow: Dictionary) -> void:
		_blows.append({"k": "blow", "amount": snappedf(blow.amount, 0.1), "hull": snappedf(blow.hull, 0.01), "armoured": snappedf(blow.armoured, 0.01),
			"source": blow.source, "attack": blow.attack, "big": _big_fight()}))
	events.part_gained.connect(func(part_id: String, source: String) -> void:
		_put({"k": "part", "part": part_id, "source": source}))
	events.reward_offered.connect(func(offers: Array) -> void: _put({"k": "choice", "of": "gate", "offers": offers.size()}))
	events.tree_offered.connect(func(_class: String, depth: int, choices: Array) -> void:
		_put({"k": "choice", "of": "tree", "depth": depth, "offers": choices.size()}))
	events.heft_class_changed.connect(func(heft_class: int, heft: float) -> void:
		_put({"k": "grew", "heft_class": heft_class, "heft": snappedf(heft, 0.01)}))
	events.activity_done.connect(func(id: String, _at: Vector3) -> void:
		_why["job"] = _tick
		_put({"k": "job", "id": id}))
	events.stage_entered.connect(func(_stage: int, _retry: bool) -> void: _put({"k": "beat", "of": "stage_entered"}))
	events.stage_cleared.connect(func(_stage: int) -> void: _put({"k": "beat", "of": "stage_cleared"}))
	events.warden_engaged.connect(func(_stage: int) -> void: _put({"k": "beat", "of": "warden_engaged"}))
	events.beacon_unsealed.connect(func(_stage: int) -> void: _put({"k": "beat", "of": "warden_beaten"}))
	events.flow_changed.connect(func(state: String) -> void: _put({"k": "beat", "of": "flow", "state": state}))
	events.boss_defeated.connect(func() -> void: _put({"k": "beat", "of": "boss_beaten"}))


# A machine that has a turn to strike now and had none a step ago starts a blow.
func _count_starts() -> void:
	var now := {}
	for enemy in get_nodes_in_group(AttackBudget.ATTACKING):
		var id := enemy.get_instance_id()
		now[id] = true
		if not _striking.has(id) and _machines.has(id):
			var kind: String = _machines[id].kind
			_starts[kind] = int(_starts.get(kind, 0)) + 1
	_striking = now


func _tell_blows() -> void:
	var bot: Object = _driver
	var told: Array[String] = bot.call("take_told")
	for i in _blows.size():
		_blows[i]["told"] = told[i] if i < told.size() else "unknown"
		_put(_blows[i])
	_blows.clear()


func _big_fight() -> bool:
	var flow: Object = _game.flow
	return flow.call("big_fight_on")


func _keep_health() -> void:
	var run: RunState = _game.run
	if not _holds or not run.alive():
		return
	if _held >= 0.0:
		var gain: float = run.hp - _held
		for blow in _blows:
			gain += blow.hull
		if gain > LUMP_HP:
			_put({"k": "mend", "amount": snappedf(gain, 0.1), "max_hp": run.max_hp})
		elif gain < -LUMP_HP:
			_put({"k": "paid", "amount": snappedf(-gain, 0.1)})
		else:
			_mended["fight" if _big_fight() else "calm"] += maxf(gain, 0.0)
	run.hp = run.max_hp * HELD_SHARE
	_held = run.hp


func _meet(enemy: Node3D, kind: String) -> void:
	_tally.arrived += 1
	_machines[enemy.get_instance_id()] = {"node": enemy, "kind": kind, "met": _now(), "hit": -1.0, "near": -1.0, "dying": false,
		"hp": float(enemy.get("max_hp")) if enemy.get("max_hp") != null else 0.0,
		"plating": float(enemy.get("plating")) if enemy.get("plating") != null else 0.0,
		"pack": -1, "elite": false, "pay": int(enemy.get("scrap_value")) if enemy.get("scrap_value") != null else 0, "heft": snappedf(_game.run.heft(), 0.01)}
	_machines[enemy.get_instance_id()].at = _place(enemy)
	if enemy.has_signal("died"):
		var id := enemy.get_instance_id()
		enemy.died.connect(func(_at: Vector3, _scrap: int) -> void:
			if _machines.has(id):
				_machines[id].dying = true)


static func _place(node: Node3D) -> Array:
	return [roundi(node.global_position.x), roundi(node.global_position.y), roundi(node.global_position.z)]


func _earned() -> void:
	var now: int = _game.run.earned_cogs
	if now <= _seen_cogs:
		_seen_cogs = now
		return
	var why := "other"
	if _tick - int(_why.get("job", -999)) <= 2:
		why = "job"
	elif _tick - int(_why.get("pickup", -999)) <= 1:
		why = "pickup"
	_put({"k": "cogs", "amount": now - _seen_cogs, "of": why})
	_seen_cogs = now


func _look() -> void:
	var ball: Vector3 = _game.player.ball_position()
	for id in _machines.keys():
		var row: Dictionary = _machines[id]
		var gone: bool = not is_instance_valid(row.node) or not row.node.is_inside_tree()
		var dead: bool = gone or (row.node.has_method("is_dead") and row.node.is_dead())
		row.dying = row.dying or (dead and not gone)
		if not dead:
			if row.near < 0.0 and row.node.global_position.distance_to(ball) < 40.0:
				row.near = _now()
			if row.node.has_meta("pack_seq"):
				row.pack = int(row.node.get_meta("pack_seq"))
			row.elite = row.node.has_meta("elite_pack")
			row.pay = int(row.node.get("scrap_value")) if row.node.get("scrap_value") != null else 0
			row.hp = maxf(row.hp, float(row.node.get("max_hp")) if row.node.get("max_hp") != null else 0.0)
			continue
		_note("kill" if row.dying else "left", row)
		_machines.erase(id)


func _note(kind: String, row: Dictionary) -> void:
	_put({"k": kind, "state": _game.flow.state_name(), "kind": row.kind, "spawned_t": row.met, "near_t": row.near, "first_hit_t": row.hit,
		"hp": row.hp, "plating": row.plating, "pack": row.pack, "spawned_at": row.at, "worth": roundi(row.pay * float(_game.flow.stage_def().get("kill_scrap", 1.0))), "elite": row.elite, "heft": row.heft})


# The light half of the horde: how many stand, stand near the ball, have come and fallen in this horde, and its nips.
func _light() -> Array:
	var crowd: Object = _game.world.light_horde
	if crowd == null:
		return [0, 0, 0, 0, 0]
	var light: Object = crowd.get("light")
	var player: Object = _game.player
	var ball: Vector3 = player.call("ball_position")
	return [light.call("alive"), light.call("near", ball, 25.0), crowd.get("poured"), crowd.get("mown"), crowd.get("nips")]


func _second() -> void:
	var run = _game.run
	var director = _game.world.director
	var ball: Vector3 = _game.player.ball_position()
	var close := 0
	var alive := 0
	# Machines at posts, and those of a pack further off than 60 m.
	var posts := 0
	var left := 0
	for id in _machines:
		var node = _machines[id].node
		if is_instance_valid(node) and node.is_inside_tree():
			alive += 1
			var one: Node3D = node
			posts += int(not one.has_meta("pack_seq"))
			left += int(one.has_meta("pack_seq") and one.global_position.distance_to(ball) > 60.0)
			if node.global_position.distance_to(ball) < 40.0:
				close += 1
	_put({"k": "tick", "starts": _starts.duplicate(), "glanced": _glanced, "thrown": _game.world.horde_leaders.thrown, "wanting": _game.world.horde_leaders.wanting, "state": _game.flow.state_name(),
		"alive": alive, "posts": posts, "left": left, "close": close, "near": _game.world.director_held(), "coming": director.arrivals.size(),
		"cap": director.cap(), "interval": snappedf(director.interval(), 0.01), "banked": director.banked,
		"kills": _tally.kills, "arrived": _tally.arrived, "hits": _tally.hits, "damage": snappedf(_tally.damage, 0.1),
		"cogs": run.cogs, "earned_cogs": run.earned_cogs, "spent_cogs": run.spent_cogs, "scrap": run.scrap,
		"heft": snappedf(run.heft(), 0.01), "heft_class": run.heft_class(), "hp": snappedf(run.hp / run.max_hp, 0.001), "max_hp": run.max_hp,
		"parts": run.parts.size(), "won_back": snappedf(run.metrics["won_back"], 0.1), "speed": snappedf(_game.player.planar_velocity().length(), 0.1),
		"price": RingRows.base_price(run.stage, "line"), "at": [roundi(ball.x), roundi(ball.y), roundi(ball.z)],
		"light": _light(), "phase": director.rhythm.phase if director.rhythm != null else -1,
		"goal": _driver.goal_now(), "mended": [snappedf(_mended.calm, 0.01), snappedf(_mended.fight, 0.01)]})
	_mended = {"calm": 0.0, "fight": 0.0}
