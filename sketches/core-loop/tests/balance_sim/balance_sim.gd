extends "res://tools/pattern_dps.gd"

# Item economy simulator. It boots the real game, holds the ball still in the air with a stated speed,
# and plays one fixed fight script against fixed machines, so every number comes from the game's own rules.
# Run it through scripts/balance-sim.mjs, which splits the work and writes the report. Method: README.md here.
#
#   godot --headless --path sketches/core-loop -s res://tests/balance_sim/balance_sim.gd -- --job=<job.json> --out=<rows.ndjson>
#   ... -- --catalogue=<catalogue.json>      writes what the game's own tables say about every item

const Parts := preload("res://src/build/parts.gd")
const Triggers := preload("res://src/build/triggers.gd")
const ShiftBoard := preload("res://src/core/shift_board.gd")
const OrderBoard := preload("res://src/core/work_orders.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Pattern := preload("res://src/combat/pattern.gd")

const WARM_UP := 6.0
const SPEED := 22.0
const START_MASS := 90.0
const RunState := preload("res://src/core/run_state.gd")
const DISTANCE := 5.0
const NEIGHBOURS := 3
const SPACING := 2.0
const KILL_HP := 60.0
const BLOW := 6.0
const LUCK_SEED := 90210
const UNCAPPED_AT := 15

# The fight script: seconds between two of each event. See README.md for where the numbers come from.
const EVERY := {
	"ram": 1.0, "bounce": 2.0, "land": 3.0, "smash": 3.0, "hit_taken": 2.0, "pickup": 0.5,
	"dash": 2.0, "hook": 4.0, "vault": 6.0, "charge": 5.0, "wreck": 3.0,
}
const HEAL_ROOM := 0.6
const QUIET_SECONDS := 6
const TAIL_SECONDS := 2
# Clocks inside items may fall on either side of the last second.
const TAIL_SLACK := 6

# The game a player starts, on the parks, instead of the old test map the parent tool measures on.
class ParkGame extends MeasurementGame:
	func _chosen_table():
		return ParkDefs


class StillMachine extends "res://src/combat/enemy.gd":
	var fell: Callable
	var _banked := 0.0

	func state_name() -> String:
		return "still"

	# Told inside the blow, as a real machine tells it: a kill that a kill's own blow makes
	# belongs to the same chain, and the game's limits on chains count it there.
	func take_damage(amount: float) -> float:
		var removed := super(amount)
		if max_hp - hp - _banked >= KILL_HP:
			_banked = max_hp - hp
			fell.call(self)
		return removed


var _mass := START_MASS
var _job := {}
var _out := ""
var _catalogue := ""
var _lost := 0.0
var _asked := 0.0
var _targets: Array = []
var _strikes := 0
var _kills := 0
var _late_kills := false
var _late: Array = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--job="):
			_job = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--job=")))
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--catalogue="):
			_catalogue = arg.trim_prefix("--catalogue=")
	_game = ParkGame.new()
	_game.test_mode = true
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if not _game.ticked or _started:
		return false
	_started = true
	if _catalogue != "":
		# Some items wait for a hook that is only there once a run has begun.
		prepare(_game, 0)
		_earn_everything()
		_write(_catalogue, JSON.stringify(_read_catalogue(), "", false))
		_game.free()
		quit(0)
		return true
	_run_job()
	return false


# A player who has earned every item: the widest pool the parks can offer.
func _earn_everything() -> void:
	for board in [ShiftBoard, OrderBoard]:
		var constants: Dictionary = board.get_script_constant_map()
		for name in constants:
			_earn_in(constants[name])


func _earn_in(rows: Variant) -> void:
	if rows is Array:
		for row in rows:
			_earn_in(row)
	elif rows is Dictionary:
		var pays: Variant = rows.get("pays")
		if pays is Dictionary and String(pays.get("item", "")) != "":
			Parts.opened_items[pays["item"]] = true
		for key in rows:
			if rows[key] is Dictionary or rows[key] is Array:
				_earn_in(rows[key])


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# --- what the game's own tables say -------------------------------------------------------------

func _read_catalogue() -> Dictionary:
	var items := {}
	var ids: Array = Parts.all_rows().keys()
	ids.append_array(Parts.all_evolved().keys())
	ids.append_array(Parts.HOTWIRED.keys())
	ids.append_array(Parts.burdens())
	var pilots: Array = _game.flow.classes.map(func(def): return String(def.id))
	var ready: Array = _game.flow.classes.map(func(def): return bool(def.body_ready))
	var offered := {}
	for i in pilots.size():
		for id in Parts.offer_pool(pilots[i], ["common", "uncommon", "rare"]):
			if not offered.has(id):
				offered[id] = []
			offered[id].append(pilots[i])
	for id in Parts.burdens():
		if ParkDefs.part_in_play(id):
			offered[id] = pilots
	for id in ids:
		if items.has(id):
			continue
		var d: Resource = Parts.def(id)
		if d == null:
			continue
		var r: Dictionary = Parts.row(id)
		items[id] = {
			"rarity": r.get("rarity", ""), "tier": r.get("tier", 1), "trigger": d.trigger, "effect": d.effect, "mods": d.mods,
			"element": d.element, "patterns": d.patterns, "punch": d.punch, "tags": Array(d.tags),
			"stack": d.stack_rule, "cap": d.stack_cap, "levels": d.levels.size(),
			"class": r.get("class_id", ""), "burden": Parts.is_burden(id), "offered_to": offered.get(id, []),
			"most": _most(id), "text": r.get("text", ""), "row": r,
		}
	return {"items": items, "pilots": pilots, "playable": ready}


# The most copies the game's offers ever hand out, or -1 where nothing stops them.
func _most(id: String) -> int:
	var held: Array = []
	while held.size() < UNCAPPED_AT:
		if Parts.stacked_out(id, held):
			return held.size()
		held.append(id)
	return -1


# --- the runs ------------------------------------------------------------------------------------

func _run_job() -> void:
	prepare(_game, int(_job["pilot"]))
	_earn_everything()
	_game.player.state.velocity = Vector3.FORWARD * SPEED
	_game.ctx.events.player_blow.connect(_on_blow)
	_game.ctx.events.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float): _strikes += 1)
	var file := FileAccess.open(_out, FileAccess.WRITE)
	# Every counted row follows another fight, the first one too.
	await _set_up({"id": "", "parts": []})
	await _fight({"seconds": WARM_UP})
	_clear_up()
	for scenario in _job["rows"]:
		if scenario.has("draft"):
			scenario["parts"] = _draft(scenario["draft"])
		var row: Dictionary
		if scenario.get("kind", "") == "chain":
			row = await _chain(scenario)
		else:
			await _set_up(scenario)
			row = await _fight(scenario)
			_clear_up()
		row["id"] = scenario["id"]
		row["parts"] = scenario["parts"]
		file.store_line(JSON.stringify(row, "", false))
		file.flush()
	file.close()
	_game.free()
	quit(0)


# Parts as a real run hands them out. A park has one gate: the game shows two, the player takes either.
# What else it gives is found, one at a time, drawn like a vault's.
func _draft(asked: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([LUCK_SEED, int(asked["luck"])])
	var pilot: String = _game.run.class_id()
	var held: Array = []
	var offered := {}  # the gates remember what they showed, and show it less
	var choices: int = _game.ctx.build.GATE_CHOICES
	var counts: Array = asked["counts"]
	for i in counts.size():
		var stage := i + 1
		for nth in int(counts[i]):
			var picks: Array
			if nth > 0:
				picks = Parts.roll_high_impact(rng, Parts.source_rarities("vault", stage), pilot, held, 1, [], offered, stage)
			else:
				var rarities: Array = Parts.gate_rarities(0, stage)
				picks = Parts.roll_for_stage(rng, rarities, pilot, held, choices, stage, [], offered) if stage >= Parts.WORLD_ESCALATION_STAGE_W2 \
					else Parts.roll_gate(rng, rarities, pilot, held, choices, stage, offered)
				picks = Parts.floor_gate(rng, picks, pilot, held, offered, choices)
				for id in picks:
					offered[id] = int(offered.get(id, 0)) + 1
			if not picks.is_empty():
				held.append(picks[rng.randi_range(0, picks.size() - 1)])
	return held


func _on_blow(blow: Dictionary) -> void:
	_asked += blow["amount"]
	_lost += blow["lost"]


# Every row starts from the same state: nothing a row left behind may reach the next one.
func _set_up(scenario: Dictionary) -> void:
	var run = _game.run
	var build = _game.ctx.build
	run.parts.clear()
	run.panels.clear()
	run.clear_curses()
	run.kills = 0
	build.effects.reset_run()
	build.reset_queues()
	# The rig every park fits by itself carries heat from fight to fight; fitting it again empties it.
	var fitted: Array = build.field_rig.recipes()
	if not fitted.is_empty():
		build.field_rig.select_recipe(fitted[0]["id"])
	# With armour on, the health that mass gave once is kept for the run. A new fight is a new run.
	var tuning = _game.ctx.tuning
	var scrap: String = tuning.option("scrap_mode")
	tuning.set_option("scrap_mode", "off")
	build.recompute()
	tuning.set_option("scrap_mode", scrap)
	# In a run the ball's weight is the scrap it wears, and that is health too.
	_mass = (float(scenario["heft"]) - 1.0) / RunState.HEFT_PER_MASS if scenario.has("heft") else START_MASS
	run.grant_start_mass(_mass)
	for id in scenario["parts"]:
		run.add_part(id, "balance_sim")
	build.recompute()
	# Without a pickup the gun would keep the shot of the build before.
	_game.ctx.spawner.register_part("", [])
	seed(LUCK_SEED + int(scenario.get("luck", 0)))
	build.loot_rng.seed = LUCK_SEED + int(scenario.get("luck", 0))
	_game.ctx.rng.seed = LUCK_SEED + int(scenario.get("luck", 0))
	for i in NEIGHBOURS + 1:
		_targets.append(_machine(BALL + Vector3.FORWARD * DISTANCE + Vector3.RIGHT * SPACING * i))
	var combat = _game.ctx.spawner
	combat.spatial_hash.rebuild(_targets)
	combat.bolts.clear()
	combat.weapon_driver.reset(combat.pattern(combat.active_weapon()))
	run.hp = run.max_hp * HEAL_ROOM
	for _tick in roundi(WARMUP / DT):
		await _step(scenario.get("kind", "") != "chain")


func _machine(at: Vector3) -> Node3D:
	var machine := StillMachine.new()
	machine.hp = 1e12
	machine.max_hp = machine.hp
	machine.plating = 0.0
	machine.fell = _credit_kill
	machine.collision_layer = 0
	machine.collision_mask = 0
	_game.add_child(machine)
	machine.global_position = at
	machine.add_to_group("enemy")
	return machine


func _clear_up() -> void:
	var combat = _game.ctx.spawner
	combat.spatial_hash.clear()
	for target in _targets:
		target.remove_from_group("enemy")
		target.free()
	_targets.clear()
	_late.clear()
	_game.ctx.build.field.clear()
	combat.bolts.clear()
	combat.effects.clear()


# The gun that is aimed by holding fires on release, best while its window is open.
func _pull_trigger() -> void:
	var gun: Dictionary = _game.ctx.spawner.weapon_driver.state_snapshot()
	if String(gun.trigger) != Pattern.TRIGGER_LOCK:
		_drive_cadence(_game)
		return
	var intent = _game.player.intent
	intent.fire_released = bool(gun.painted) and bool(gun.window_open)
	intent.fire_pressed = bool(gun.ready)
	intent.fire_held = not intent.fire_released


# One tick in one real physics frame: several rules allow a thing once per frame.
func _step(firing: bool) -> void:
	await physics_frame
	var intent = _game.player.intent
	if firing:
		_pull_trigger()
	else:
		intent.fire_held = false
		intent.fire_pressed = false
	for machine in _late.duplicate():
		_credit_kill(machine)
		_late.erase(machine)
	_tick_combat(_game)


# The machines never fall, so all builds fight the same crowd. Each time one has lost a whole
# machine's health, the game is told of a kill.
func _credit_kill(machine: Node3D) -> void:
	if _late_kills and not _late.has(machine):
		_late.append(machine)
		return
	_kills += 1
	_game.run.record_kill("chaser", machine.global_position, 0, machine.last_damage_source)
	# Loot would make every later row stronger, whatever its items are.
	_game.ctx.build.scrap.clear()


func _synergy_done() -> float:
	return _game.ctx.spawner.delivered_damage()["by_action"].get("synergy", 0.0)


func _damage_done() -> Array:
	return _targets.map(func(target): return target.max_hp - target.hp)


func _event(name: String) -> void:
	var events = _game.ctx.events
	var combat = _game.ctx.spawner
	var target: Node3D = _targets[0]
	match name:
		"ram":
			combat.strike(target, "ram", SPEED)
		"bounce":
			events.enemy_rebounded.emit(target, SPEED * 0.6)
		"land":
			events.landed.emit(14.0)
		"smash":
			events.slammed.emit(BALL, SPEED, 1.0)
			combat.strike(target, "slam", SPEED)
		"hit_taken":
			_take_hit()
		"pickup":
			_game.ctx.build.post_trigger(Triggers.Kind.ON_PICKUP, "scrap", Triggers.DISCRETE_PROC, BALL)
		"dash":
			events.dashed.emit(Vector3.FORWARD)
		"hook":
			events.grapple_released.emit()
		"vault":
			events.vault_kicked.emit(BALL, SPEED)
		"charge":
			events.gauge_released.emit("special", 0.8)
		"wreck":
			combat.wreck_hit(_targets[1], Vector3.RIGHT, 14.0, 20.0)


# Health sits at one level before every blow, so what heals between two blows shows as smaller loss.
func _take_hit() -> void:
	var run = _game.run
	var level: float = run.max_hp * HEAL_ROOM
	_lost -= run.hp - level
	run.hp = level
	run.damage(BLOW, "chaser", {"from": _targets[0].global_position})
	run.hp = level
	run.mass = _mass


func _fight(scenario: Dictionary) -> Dictionary:
	var run = _game.run
	var combat = _game.ctx.spawner
	var ticks := roundi(float(scenario.get("seconds", 10.0)) / DT)
	var every := {}
	for name in EVERY:
		every[name] = roundi(EVERY[name] / DT)
	var before := _damage_done()
	var shots_before: int = combat.volleys
	var synergy_before := _synergy_done()
	_strikes = 0
	_kills = 0
	_asked = 0.0
	_lost = 0.0
	_game.ctx.build.effects.procs = {}
	run.hp = run.max_hp * HEAL_ROOM
	for tick in ticks:
		for name in every:
			if tick % every[name] == every[name] >> 1:
				_event(name)
		await _step(true)
	var after := _damage_done()
	var seconds := ticks * DT
	var dealt: Array = []
	for i in after.size():
		dealt.append((after[i] - before[i]) / seconds)
	var loss: float = maxf(0.0, _lost / maxf(_asked, 0.001))
	# Armour takes its share of every blow while scrap is left, the hull the rest.
	var pool: float = minf(run.max_hp + _mass / run.scrap_per_hp, run.max_hp / maxf(1.0 - run.armour_share, 0.01))
	return {
		"single": dealt[0], "crowd": dealt.reduce(func(a, b): return a + b, 0.0), "ram": combat.punch_of("ram", SPEED),
		"heft": combat.heft(), "panels": run.panels.size(), "max_hp": run.max_hp, "loss": loss, "ehp": pool / maxf(loss, 0.01),
		"asked": _asked, "shots": (combat.volleys - shots_before) / seconds, "strikes": _strikes / seconds, "synergy": (_synergy_done() - synergy_before) / seconds, "kills": _kills, "held": run.parts.size(),
		"mods": _game.ctx.build.sheet.mods, "procs": _game.ctx.build.item_procs(),
		"power": _game.ctx.build.sheet.power(),
	}


# One of everything, then silence. Strikes that still land at the end belong to a chain that feeds itself,
# or to an item that works on a clock of its own: the same silence without the opening tells them apart.
func _quiet(opening: bool, seconds: int) -> Array:
	if opening:
		for name in EVERY:
			_event(name)
		for _tick in roundi(0.5 / DT):
			await _step(true)
	var per_second: Array = []
	for _second in seconds:
		_strikes = 0
		for _tick in roundi(1.0 / DT):
			await _step(false)
		per_second.append(_strikes)
	return per_second


func _feeds_itself(parts: Array) -> Dictionary:
	var out := {}
	for opening in [false, true]:
		await _set_up({"parts": parts, "kind": "chain"})
		out["opened" if opening else "control"] = await _quiet(opening, QUIET_SECONDS)
		_clear_up()
	out["endless"] = _tail(out["opened"]) > _tail(out["control"]) + TAIL_SLACK
	return out


func _tail(per_second: Array) -> int:
	return per_second.slice(-TAIL_SECONDS).reduce(func(a, b): return a + b, 0)


# A group whose strikes never end is cut down to the fewest items, and the fewest copies, that still do it.
func _chain(scenario: Dictionary) -> Dictionary:
	var parts: Array = scenario["parts"]
	_late_kills = scenario.get("late_kills", false)
	var row := await _feeds_itself(parts)
	if not row["endless"] or _late_kills:
		_late_kills = false
		return row
	var held: Array = parts.duplicate()
	for id in _kinds(parts):
		var without: Array = held.filter(func(other): return other != id)
		if (await _feeds_itself(without))["endless"]:
			held = without
	for id in _kinds(held):
		while held.count(id) > 1:
			var fewer := held.duplicate()
			fewer.erase(id)
			if not (await _feeds_itself(fewer))["endless"]:
				break
			held = fewer
	row["smallest"] = held
	return row


func _kinds(parts: Array) -> Array:
	var out: Array = []
	for id in parts:
		if not out.has(id):
			out.append(id)
	return out
