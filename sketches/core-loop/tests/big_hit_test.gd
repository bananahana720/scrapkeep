# smoke: timeout=600s fixed-fps=90
extends SceneTree
# guards: src/presentation/great_boss.gd enter_arena
# The rules hits on the ball share. Every script that lands a marked blow is
# found by reading the source, and each one that pushes is fired at a ball
# rolling 8, 14 and 24 m/s: the ball keeps its speed and line. The rogue's and
# mini-boss's pushes come from eight sides; the Warden and Brindle attack for
# themselves. Then what a hit costs in each fight, speed as armour against a
# pack, the space between two hits, mending in a big fight, and that a big hit
# looks apart from a pack hit.
# PLANT --plant-raw-shove -> [rogue sweep keeps 90% speed]
# PLANT --plant-no-gap -> [90 Hz: a second big hit inside 0.8 s is refused]
# PLANT --plant-stone-asks-nobody -> [the great ball on its round: a refused blow costs nothing and throws nobody]
# PLANT --plant-stone-stops -> [the great ball on its round keeps 90% of a ball's speed]
# PLANT --plant-own-scale -> [no fight passes its own scale]
# PLANT --plant-old-blows -> [stage 1: a usual ball with no scrap left outlives 2 big hits and dies at the next]
# PLANT --plant-waking-shove -> [the Waking's blow keeps 90% of 24 m/s and turns at most 25 degrees]
# PLANT --plant-glaze-shoves -> [the glazed Warden's fan keeps 90% of 24 m/s and turns at most 25 degrees]
# PLANT --plant-glaze-brakes -> [the glazed Warden's wheel takes no speed from a ball], [the glazed Warden's steam takes no speed from a ball]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Arena := preload("res://src/boss/arena.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const PitOreFall := preload("res://src/combat/pit_ore_fall.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const RunState := preload("res://src/core/run_state.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const CaissonRig := preload("res://src/combat/caisson_rig.gd")
const WardenDam := preload("res://src/combat/warden_dam.gd")
const WardenFlume := preload("res://src/combat/warden_flume.gd")
const WardenGlaze := preload("res://src/combat/warden_glaze.gd")
const GlazePhrase := preload("res://src/combat/glaze_phrase.gd")
const Warden := preload("res://src/combat/warden.gd")
const WardenMind := preload("res://src/combat/warden_mind.gd")
const Flow := preload("res://src/core/flow.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GreatRound := preload("res://src/world/great_round.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const PerchPhrase := preload("res://src/world/events/perch_phrase.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [8.0, 14.0, 24.0]
const SIDES := 8
const KEPT := 0.9
const TURN_MAX_DEG := 25.0
# What a throw leaves of the speed: all of it, less what the air takes in the ticks measured.
const THROWN_KEPT := 0.98
# The slowest and the fastest: glaze_warden_test throws it at more speeds from more sides.
const THROWN_SPEEDS := [8.0, 34.0]
const THROWN_SIDES := 4
const MEASURE_TICKS := 2
# Under cruise, where a pack's ordinary strikes still cost.
const PACK_SPEED := 12.0
# The usual full health of a player in each stage and boss fight, over 100.
const STAGE_SCALES := [1.0, 1.35, 1.4, 1.6, 1.6, 1.6]
const BOSS_SCALES := {"brindle": 1.5, "waking": 1.6, "mind": 1.6}
# How this test drives each machine that pushes with a marked blow, and the ones
# whose blows are damage alone. A machine in neither fails the test.
const FIRED := ["boss/boss.gd", "boss/waking.gd", "combat/caisson_rig.gd", "combat/miniboss.gd", "combat/pit_ore_fall.gd", "combat/rogue.gd", "combat/warden.gd",
	"combat/warden_dam.gd", "combat/warden_flume.gd", "combat/warden_glaze.gd", "combat/warden_mind.gd", "presentation/great_boss.gd", "world/events/perch_phrase.gd", "world/great_round.gd"]
const DAMAGE_ONLY := ["boss/mind.gd", "combat/warden_islands.gd"]
# The great ball throws whoever is in front of it aside, so it turns them. What they rolled along their own way stays all the same.
const STONE_SPEEDS := [8.0, 14.0, 24.0, 34.0]
const STONE_STAGE := 8
# The marks of the glazed Warden's blows, as its phrase lays them down.
const GLAZE_MARKS := {"fan": ["wedge", GlazePhrase.FAN_M, GlazePhrase.FAN_HALF], "roll": ["lane", 40.0, GlazePhrase.LANE_HALF_M], "cross": ["lane", GlazePhrase.CROSS_M, GlazePhrase.LANE_HALF_M],
	"tail": ["ring", GlazePhrase.TAIL_M, 0.0], "land": ["ring", GlazePhrase.LANDS_M, 0.0]}
# Out in his charge's reach and still on the flat floor, where no slope takes speed.
const CHARGE_SPOT_R := 36.0
const PUSHES := ["crowd_control(", "set_velocity", "apply_central", "add_external_accel", "shove_ball("]

class BoltMark extends RefCounted:
	var center := Vector3.ZERO

	func contains(point: Vector3) -> bool:
		return Vector2(point.x - center.x, point.z - center.z).length() < WardenMind.MARK_M


# The glazed Warden's fight without its phrase: one blow out of its mark, its wheel or its steam, when the test says so.
class GlazeFight extends WardenGlaze:
	func take(w: Warden) -> void:
		_w = weakref(w)

	func strike(w: Warden, mark: Dictionary) -> void:
		_on_mark(mark)
		_blow(w, mark.id, mark.serial)
		_drop_sign(mark.serial)

	# As it begins to roll across the way of a ball at `at` that comes along `dir` and is at its wheel.
	func roll_at(w: Warden, at: Vector3, dir: Vector3) -> void:
		phrase.state = &"roll"
		phrase.t = 0.0
		phrase.long = 3.0
		for i in 120:
			phrase.from = at.slide(Vector3.UP) + dir * (12.0 - 0.1 * i)
			phrase.to = phrase.from + Vector3.BACK * 40.0
			if nearest(at).distance_to(at) <= 0.7:
				break
		_touch(w, at, _ball_speed(w))

	# As the steam goes up, with the ball at `at` in the pool.
	func steam_at(at: Vector3, dir: Vector3) -> void:
		_pool = at + dir * 8.0
		_middle = at + Vector3.BACK * 54.0
		_on_state(&"thrown")

	func _send(w: Warden, velocity: Vector3, cause: String) -> void:
		if not T.plant_active("--plant-glaze-brakes"):
			super(w, velocity, cause)
			return
		# At its own speed, however fast the ball came.
		var ball: PlayerBall = w.target
		ball.set_velocity_now(velocity, cause)


var _t := T.new("big_hit_test")
var _game
var _spot := Vector3.ZERO
var _landed := 0
var _sources: Array[String] = []
var _mine: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
	# The other machines take minutes, and these faults are the stone's alone.
	if T.plant_active("--plant-stone-stops") or T.plant_active("--plant-stone-asks-nobody"):
		await _check_great_ball()
		var grown: Node = _game
		grown.free()
		quit(_t.verdict())
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var source := Intent.Scripted.new()
	_game.player.source = source
	_game.flow.force_warden = false
	Harness.start_run(_game)
	var flow: Flow = _game.flow
	flow.enter_stage(1, Vector3.ZERO, false)
	for i in 180:
		await physics_frame
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	var run: RunState = _game.run
	run.set_max_hp(100000.0)
	_game.run.hp = 100000.0
	var events: GameEvents = _game.events
	var _e1 := events.player_blow.connect(func(blow: Dictionary) -> void:
		_landed += 1
		_sources.append(blow["source"]))
	_spot = _game.player.ball_position()
	if T.plant_active("--plant-glaze-shoves") or T.plant_active("--plant-glaze-brakes"):
		await _check_glaze()
		var braked: Node = _game
		braked.free()
		quit(_t.verdict())
		return
	_check_every_hitter_is_driven()
	_check_no_fight_sets_its_own_cost()
	if T.plant_active("--plant-old-blows"):
		ChallengeDials.set_rung({})
	_check_what_each_fight_costs()
	if T.plant_active("--plant-old-blows"):
		var early: Node = _game
		early.free()
		quit(_t.verdict())
		return
	await _check_roster()
	_check_gap()
	await _check_refused_hit_does_not_push()
	_check_mending()
	await _check_speed_armour()
	await _check_shielded()
	await _check_one_booking()
	await _check_big_hit_reads_apart()
	await _check_warden_pulse()
	await _check_crown_bolt()
	await _check_glaze()
	await _check_perch_strike()
	await _check_caisson_jet()
	await _check_brindle()
	await _check_waking()
	_check_a_warden_of_his_own()
	var old: Node = _game
	old.free()
	await _check_great_ball()
	_game.free()
	quit(_t.verdict())


func _check_every_hitter_is_driven() -> void:
	var sources := {}
	_read("res://src", sources)
	var found: Array = sources.keys().filter(func(file: String) -> bool:
		return not _calls(sources[file], "deal_big_hit(").is_empty() or not _calls(sources[file], ".big_hit(").is_empty())
	_t.check("there are machines with marked blows", not found.is_empty())
	_t.eq("each machine with a marked blow is driven here", found.filter(func(file: String) -> bool: return file not in FIRED and file not in DAMAGE_ONLY), [])
	for file in DAMAGE_ONLY:
		_t.check("%s still only takes health" % file, file in found and not PUSHES.any(func(push: String) -> bool: return String(sources[file]).contains(push)))


# How hard a fight hits is one number in its stage or boss row. An attacker
# names at most a harder-run dial, and none works out a cost from the player.
func _check_no_fight_sets_its_own_cost() -> void:
	var sources := {}
	_read("res://src", sources)
	if T.plant_active("--plant-own-scale"):
		sources["plant.gd"] = "warden.deal_big_hit(push, 1.0)"
	var calls := 0
	var own: Array = []
	for file in sources:
		var code: String = sources[file]
		for args in _calls(code, "deal_big_hit("):
			calls += 1
			if args.size() > 1 and not args[1].begins_with("\""):
				own.append("%s: deal_big_hit(%s)" % [file, ", ".join(args)])
		for args in _calls(code, ".big_hit("):
			calls += 1
			if args.size() > 1 and not args[1].contains("ChallengeDials."):
				own.append("%s: big_hit(%s)" % [file, ", ".join(args)])
		for args in _calls(code, "hit_player.emit("):
			if args[0].contains("max_hp"):
				own.append("%s: hit_player.emit(%s)" % [file, ", ".join(args)])
		if file not in ["core/run_state.gd", "combat/enemy.gd"] and code.contains("DamageRule.marked("):
			own.append("%s: DamageRule.marked" % file)
		if file != "combat/enemy.gd" and RegEx.create_from_string("\\bbig_scale\\s*=[^=]").search(code) != null:
			own.append("%s: sets big_scale" % file)
	_t.check("there are big hits to read", calls >= 8, "%d calls" % calls)
	_t.check("no fight passes its own scale", own.is_empty(), "; ".join(own))
	var payers: Array = sources.keys().filter(func(file: String) -> bool: return file != "core/run_state.gd" and String(sources[file]).contains(".mend_piece("))
	_t.eq("pieces are paid for in one place", payers, ["core/flow.gd"])


func _read(dir: String, into: Dictionary) -> void:
	for sub_dir in DirAccess.get_directories_at(dir):
		_read(dir.path_join(sub_dir), into)
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			into[dir.path_join(file).trim_prefix("res://src/")] = FileAccess.get_file_as_string(dir.path_join(file))


# The arguments of each call of `name` in `code`, declarations left out.
func _calls(code: String, name: String) -> Array:
	var out: Array = []
	var at := code.find(name)
	while at >= 0:
		if code.substr(maxi(0, at - 5), mini(at, 5)) != "func ":
			var args: Array = []
			var depth := 0
			var start := at + name.length()
			for i in range(start, code.length()):
				var c := code[i]
				if c in ["(", "[", "{"]:
					depth += 1
				elif c in [")", "]", "}"]:
					depth -= 1
				if depth < 0 or (depth == 0 and c == ","):
					args.append(code.substr(start, i - start).strip_edges())
					start = i + 1
				if depth < 0:
					break
			out.append(args)
		at = code.find(name, at + name.length())
	return out


# Every stage and boss row says how hard it hits. A run doubles that (RunTier.BLOW_SIZE), so a ball with the health a
# player usually has there dies at the fifth big hit while its scrap pays half of each, and at the third with no scrap left.
func _check_what_each_fight_costs() -> void:
	for table in [AlphaDefs.DEFS, ParkDefs.DEFS]:
		_t.eq("each stage's row says how hard it hits", table.map(func(row: Dictionary): return row.get("big_hit")), STAGE_SCALES)
	_t.check("the slice's stages say it too", SliceDefs.DEFS.all(func(row: Dictionary): return row.has("big_hit")))
	var fights: Array = []
	for stage in STAGE_SCALES.size():
		fights.append({"name": "stage %d" % (stage + 1), "stage": stage + 1, "boss": false, "scale": STAGE_SCALES[stage]})
	for id in Worlds.BOSSES:
		var world: int = Worlds.ROWS.filter(func(row: Dictionary): return row["boss"] == id)[0]["id"]
		fights.append({"name": id, "stage": _game.ctx.stages.last_of(world), "boss": true, "scale": BOSS_SCALES.get(id, 0.0)})
	var held_stage: int = _game.run.stage
	var held_state: int = _game.flow.state
	for fight in fights:
		_game.run.stage = fight["stage"]
		_game.flow.state = _game.flow.BOSS if fight["boss"] else _game.flow.STAGE
		for with_scrap: bool in [true, false]:
			var events := GameEvents.new()
			var run := RunState.new(events)
			run.fight_scale_hook = _game.flow.hit_scale
			run.set_max_hp(100.0 * fight["scale"])
			run.hp = run.max_hp
			run.armor_mode = true
			run.mass = 100000.0 if with_scrap else 0.0
			var survives := 4 if with_scrap else 2
			for i in survives:
				run.advance(1.0, false)
				var _hit := run.big_hit("test")
			var before_last := run.hp
			run.advance(1.0, false)
			var _last := run.big_hit("test")
			var _r6 := _t.check("%s: a usual ball %s outlives %d big hits and dies at the next" % [fight["name"], "whose scrap pays half" if with_scrap else "with no scrap left", survives],
				before_last > 0.0 and not run.alive(), "health %.1f after %d, %.1f after the next, scale %.2f" % [before_last, survives, run.hp, _game.flow.hit_scale()])
			events.free()
	_game.run.stage = held_stage
	_game.flow.state = held_state
	_t.eq("a harder run multiplies on top", _game.run.marked(1.3), DamageRule.marked(1.3 * _game.flow.hit_scale()))


# `warden_hit` in a stage's row is for that stage's Warden alone: the other Wardens and every other machine on the way hit
# as hard as before.
func _check_a_warden_of_his_own() -> void:
	for row: Dictionary in ParkDefs.DEFS:
		_t.eq("stage %d: its Warden hits as his row says" % row["stage"], _game.combat.warden_spec(row["stage"])["hit_scale"], row.get("warden_hit", 1.0))
	_t.eq("no Warden has a cost of his own", ParkDefs.DEFS.filter(func(row: Dictionary) -> bool: return row.has("warden_hit")).map(func(row: Dictionary) -> int: return row["stage"]), [])
	var took: Array[float] = []
	for kind: String in ["warden", "miniboss"]:
		var machine = _spawn(kind)
		machine.hit_player.connect(func(damage: float, _push: Vector3): took.append(damage))
		for scale: float in [1.0, 1.6]:
			machine.spec["hit_scale"] = scale
			machine.deal_big_hit(Vector3.ZERO)
	_t.eq("each blow was dealt", took.size(), 4)
	_t.near("a Warden with 1.6 in his row hits 1.6 times as hard", took[1], took[0] * 1.6, 0.001)
	_t.near("another machine does not read it", took[3], took[2], 0.001)


# Each row lands one attack with its own push pointing along `dir`, through the
# enemy's public door, so combat decides what the ball feels.
func _roster() -> Array:
	var rows: Array = []
	var rogue = _spawn("rogue_crane")
	for id in Rogue.ATTACKS:
		rows.append({"name": "rogue %s" % id, "push": true, "fire": func(dir: Vector3):
			rogue.deal_big_hit(Rogue.strike_push(id, dir))})
	var mini = _spawn("miniboss")
	rows.append({"name": "miniboss slam", "push": true, "fire": func(dir: Vector3):
		mini.deal_big_hit(Miniboss.slam_push(dir))})
	rows.append({"name": "miniboss charge", "push": true, "fire": func(dir: Vector3):
		mini.deal_big_hit(Miniboss.charge_push(dir))})
	rows.append({"name": "hoist ore", "push": true, "fire": func(dir: Vector3):
		mini.deal_big_hit(PitOreFall.rock_push(dir))})
	var warden = _spawn("warden")
	for kind in ["water", "timber", "steam"]:
		rows.append({"name": "Dam Warden's %s" % kind, "push": true, "fire": func(dir: Vector3):
			warden.deal_big_hit(WardenDam.strike_push(kind, dir))})
	for kind in ["vent", "jet", "flood", "stamp"]:
		rows.append({"name": "Flume Warden's %s" % kind, "push": kind != "stamp", "fire": func(dir: Vector3):
			warden.deal_big_hit(WardenFlume.strike_push(kind, dir))})
	_t.check("the roster has the attacks of the rogue, the mini-boss, the hoist and the two water Wardens", rows.size() == Rogue.ATTACKS.size() + 10 and not Rogue.ATTACKS.is_empty(), "%d rows" % rows.size())
	return rows


func _check_big_hit_reads_apart() -> void:
	var juice = _game.presentation.juice
	var mini = _spawn("miniboss")
	var seen := {}
	for case in ["pack", "big", "big, reduced motion"]:
		juice.set_reduced_motion(case == "big, reduced motion")
		var shards := int(juice.vfx.spawned.get("burst_debris", 0))
		var row := {"name": case, "push": false, "fire": func(dir: Vector3):
			if case == "pack":
				mini.hit_player.emit(10.0, dir)
			else:
				mini.deal_big_hit(Miniboss.charge_push(dir))}
		await _strike(row, Vector3.RIGHT * PACK_SPEED, Vector3.BACK)
		seen[case] = {"span": juice.vfx.scrape.span(), "shards": int(juice.vfx.spawned.get("burst_debris", 0)) - shards}
	juice.set_reduced_motion(false)
	_t.check("a big hit scrapes more of the rim than a pack hit", seen["big"]["span"] > seen["pack"]["span"], str(seen))
	_t.check("a big hit throws armour shards and a pack hit none", seen["big"]["shards"] > 0 and seen["pack"]["shards"] == 0, str(seen))
	_t.check("reduced motion keeps the shards still", seen["big, reduced motion"]["shards"] == 0, str(seen))


# The Warden's own pulse, run by the Warden: it must reach a rolling ball, and
# neither its blow nor its lift may cost speed. The Dam's Warden never pulses, so it stands here as a plain one.
func _check_warden_pulse() -> void:
	var warden = _spawn("warden")
	warden.set_mount_driver(null)
	warden.spec = warden.spec.merged({"park_landmark": false}, true)
	warden.collision_layer = 0
	warden.collision_mask = 0
	for speed: float in SPEEDS:
		_clear_strays()
		warden.set_physics_process(true)
		_game.run.advance(1.0)
		_game.run.hp = 100000.0
		_landed = 0
		var before: Vector3 = Vector3.RIGHT * float(speed)
		var frames := 0
		# The ball is held on the ground under its core.
		while _landed == 0 and frames < 900:
			var core: Vector3 = warden.global_position
			Harness.put_ball(_game, Vector3(core.x, _game.ctx.terrain.height(core.x, core.z + 0.5) + 1.0, core.z + 0.5), before)
			await physics_frame
			frames += 1
		warden.set_physics_process(false)
		for i in MEASURE_TICKS:
			await physics_frame
		var after := _flat(_game.player.state.velocity)
		_t.check("the Warden's pulse reaches a ball at %d m/s" % speed, _landed > 0, "%d frames" % frames)
		_t.check("the Warden's pulse keeps 90%% of %d m/s" % speed, after.length() >= KEPT * speed, "%.1f m/s" % after.length())


# The Crown Warden's bolt, struck by the driver that aims it: it reaches a ball on its mark and
# throws it up, never along the ground.
func _check_crown_bolt() -> void:
	var warden = _spawn("warden")
	var driver = WardenMind.new()
	for on_mark in [true, false]:
		var mark := BoltMark.new()
		mark.center = _spot if on_mark else _spot + Vector3.RIGHT * 50.0
		var row := {"name": "crown bolt", "push": false, "fire": func(_dir: Vector3): driver.strike_ground(warden, mark)}
		for speed in SPEEDS:
			var moved: Array = await _strike(row, Vector3.RIGHT * speed, Vector3.BACK)
			if not on_mark:
				_t.check("the Crown's bolt spares a ball off its mark at %d m/s" % speed, _landed == 0)
				continue
			_t.check("the Crown's bolt reaches a ball at %d m/s" % speed, _landed > 0)
			_t.check("the Crown's bolt keeps 90%% of %d m/s" % speed, _flat(moved[1]).length() >= KEPT * speed, "%.1f m/s" % _flat(moved[1]).length())


# The glazed Warden's five blows, each out of its own mark, and then what throws the ball on purpose.
func _check_glaze() -> void:
	var warden: Warden = _spawn("warden")
	var fight := GlazeFight.new()
	fight.take(warden)
	var serial := [0]
	for id: String in GLAZE_MARKS:
		var shape: Array = GLAZE_MARKS[id]
		for on_mark: bool in [true, false]:
			var from := _spot + (Vector3.ZERO if shape[0] == "ring" else Vector3.LEFT * 8.0) + (Vector3.ZERO if on_mark else Vector3.BACK * 80.0)
			var row := {"name": id, "push": false, "fire": func(_dir: Vector3) -> void:
				serial[0] += 1
				fight.strike(warden, {"id": id, "serial": serial[0], "shape": shape[0], "from": from, "dir": Vector3.RIGHT, "reach": shape[1], "half": shape[2], "wait": 1.2, "left": 0.0, "live": 1.0, "on": true})
				if T.plant_active("--plant-glaze-shoves"):
					var player: PlayerBall = _game.player
					player.add_external_accel(Vector3.BACK * 12.0 * Engine.physics_ticks_per_second)}
			for speed: float in SPEEDS:
				var moved: Array = await _strike(row, Vector3.RIGHT * speed, Vector3.BACK)
				if not on_mark:
					var _r10 := _t.check("the glazed Warden's %s spares a ball off its mark at %d m/s" % [id, speed], _landed == 0)
					continue
				var before: Vector3 = moved[0]
				var after: Vector3 = moved[1]
				var turned := rad_to_deg(_flat(before).angle_to(_flat(after)))
				var _r11 := _t.check("the glazed Warden's %s reaches a ball at %d m/s" % [id, speed], _landed == 1)
				var _r12 := _t.check("the glazed Warden's %s keeps 90%% of %d m/s and turns at most 25 degrees" % [id, speed], _flat(after).length() >= KEPT * speed and turned <= TURN_MAX_DEG,
					"%.1f m/s, %.1f degrees" % [_flat(after).length(), turned])
	for what: String in ["wheel", "steam"]:
		var met := 0
		var worst := INF
		for speed: float in THROWN_SPEEDS:
			for side in THROWN_SIDES:
				var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * side / THROWN_SIDES)
				var row := {"name": what, "push": false, "fire": func(_dir: Vector3) -> void:
					var player: PlayerBall = _game.player
					if what == "wheel":
						fight.roll_at(warden, player.shown_position(), dir)
					else:
						fight.steam_at(player.shown_position(), dir)}
				var moved: Array = await _strike(row, dir * speed, Vector3.BACK)
				var before: Vector3 = moved[0]
				var after: Vector3 = moved[1]
				met += int(after.y > 3.0)
				worst = minf(worst, _flat(after).length() / _flat(before).length())
		var _r13 := _t.check("the glazed Warden's %s throws the ball" % what, met * 2 >= THROWN_SPEEDS.size() * THROWN_SIDES, "%d of %d" % [met, THROWN_SPEEDS.size() * THROWN_SIDES])
		var _r14 := _t.check("the glazed Warden's %s takes no speed from a ball" % what, worst >= THROWN_KEPT, "worst %.3f of it" % worst)


# The strikes that come down round the Crown's hand as it gets up, landed by the phrase that marks them: they lift a ball
# that stays there and take nothing of its speed.
func _check_perch_strike() -> void:
	var hand := _spawn("warden")
	for on_mark: bool in [true, false]:
		var row := {"name": "perch strike", "push": false, "fire": func(_dir: Vector3) -> void:
			var phrase := PerchPhrase.new(hand, null)
			var player: PlayerBall = _game.player
			phrase.shut(player.shown_position() + (Vector3.ZERO if on_mark else Vector3.RIGHT * 50.0))
			phrase.step(PerchPhrase.WARN + 0.1)}
		for speed: float in SPEEDS:
			var moved: Array = await _strike(row, Vector3.RIGHT * speed, Vector3.BACK)
			if not on_mark:
				var _r7 := _t.check("the hand's strike spares a ball off its mark at %d m/s" % speed, _landed == 0)
				continue
			var before: Vector3 = moved[0]
			var after: Vector3 = moved[1]
			var turned := rad_to_deg(_flat(before).angle_to(_flat(after)))
			var _r8 := _t.check("the hand's strike reaches a ball at %d m/s" % speed, _landed > 0)
			var _r9 := _t.check("the hand's strike keeps 90%% of %d m/s and turns at most 25 degrees" % speed, _flat(after).length() >= KEPT * speed and turned <= TURN_MAX_DEG, "%.1f m/s, %.1f degrees" % [_flat(after).length(), turned])


# The Sinkhole caisson's steam jet, erupted through CaissonRig.drop: it reaches a ball on its mark,
# lifts it, and keeps its speed and line.
func _check_caisson_jet() -> void:
	var warden = _spawn("warden")
	var holder := Node3D.new()
	_game.add_child(holder)
	var rig := CaissonRig.new()
	holder.add_child(rig)
	rig.build(_spot, [], _game.ctx.terrain, Vector2(40.0, 4.0))
	for on_mark in [true, false]:
		var mark_at := _spot if on_mark else _spot + Vector3.RIGHT * 50.0
		var row := {"name": "caisson jet", "push": false, "fire": func(_dir: Vector3):
			rig.loosen(_game.ctx.terrain, mark_at, true)
			rig.drop(CaissonRig.WARN, warden, null)}
		for speed in SPEEDS:
			var moved: Array = await _strike(row, Vector3.RIGHT * speed, Vector3.BACK)
			if not on_mark:
				_t.check("the caisson's jet spares a ball off its mark at %d m/s" % speed, _landed == 0)
				continue
			var before := _flat(moved[0])
			var after := _flat(moved[1])
			_t.check("the caisson's jet reaches a ball at %d m/s" % speed, _landed > 0 and not _sources.is_empty() and _sources.back() == "caisson_jet")
			_t.check("the caisson's jet keeps 90%% of %d m/s" % speed, after.length() >= KEPT * speed, "%.1f m/s" % after.length())
			_t.check("the caisson's jet turns at most 25 degrees at %d m/s" % speed, rad_to_deg(before.angle_to(after)) <= TURN_MAX_DEG, "%.1f degrees" % rad_to_deg(before.angle_to(after)))
		if on_mark:
			var thrown: Array = await _strike(row, Vector3.ZERO, Vector3.BACK)
			_t.check("the caisson's jet still lifts a stopped ball", _landed > 0 and thrown[1].y > 1.0, "%.2f m/s up" % thrown[1].y)
	holder.queue_free()


# From cruise up a pack's strike glances: it costs nothing and takes no speed.
func _check_speed_armour() -> void:
	var mini = _spawn("miniboss")
	var row := {"name": "pack", "push": true, "fire": func(dir: Vector3): mini.hit_player.emit(10.0, dir * 8.0)}
	var cruise: float = _game.ctx.tuning.f("cruise")
	var glances := []
	var hear := func(from: Vector3): glances.append(from - _game.player.ball_position())
	_game.events.blow_glanced.connect(hear)
	for speed in [8.0, cruise - 1.0, cruise + 0.1, 19.97, 24.0]:
		glances.clear()
		var moved: Array = await _strike(row, Vector3.RIGHT * speed, Vector3.LEFT)
		var cost: float = 100000.0 - _game.run.hp
		if speed < cruise:
			_t.check("a pack hit costs a ball at %.1f m/s" % speed, cost > 0.0 and glances.is_empty(), "cost %.2f, glances %s" % [cost, glances])
		else:
			_t.check("a pack hit costs a ball at %.1f m/s nothing and takes no speed" % speed,
				cost == 0.0 and _flat(moved[1]).length() >= KEPT * speed, "cost %.2f, %.1f m/s" % [cost, _flat(moved[1]).length()])
			# The pack stands diagonally ahead and pushes straight back: the place it stands counts, not the push.
			var stands: Vector3 = (mini.global_position - _game.player.ball_position()).normalized()
			_t.check("and it says once from which side it slid off", glances.size() == 1 and glances[0].normalized().dot(stands) > 0.99
				and stands.dot(Vector3.RIGHT) < 0.9, "%s, stands %s" % [glances, stands])
	_game.events.blow_glanced.disconnect(hear)


# Nothing counts in a grace time or on the ride out.
func _check_shielded() -> void:
	var mini = _spawn("miniboss")
	_game.run.stage = 3
	_t.near("a run's marked hit costs what flow says of the stage it is in", _game.run.marked(), 28.0, 0.001)
	_game.run.stage = 1
	_t.eq("the ride out is wired to flow", _game.run.ride_out_hook.get_method(), &"calm")
	var riding: Callable = _game.run.ride_out_hook
	for case in ["on the ride out", "in grace time"]:
		for kind in ["pack", "big"]:
			var row := {"name": kind, "push": true, "fire": func(dir: Vector3):
				if case == "on the ride out":
					_game.run.ride_out_hook = func(): return true
				else:
					_game.run.grant_consumable_grace(2.0)
				if kind == "pack":
					mini.hit_player.emit(10.0, dir * 8.0)
				else:
					mini.deal_big_hit(Miniboss.charge_push(dir))
					_game.run.big_hit("test")
					_game.run.damage(10.0, "test")}
			var moved: Array = await _strike(row, Vector3.ZERO, Vector3.BACK)
			_t.check("%s a %s hit costs nothing and pushes nothing" % [case, kind],
				_game.run.hp == 100000.0 and _flat(moved[1]).length() < 1.0, "health %.1f, %.1f m/s" % [_game.run.hp, _flat(moved[1]).length()])
			_game.run.ride_out_hook = riding
			_game.run.advance(3.0)


# One booking for the whole field: two attackers striking together land once.
func _check_one_booking() -> void:
	var rogue = _spawn("rogue_crane")
	var mini = _spawn("miniboss")
	for case in [["pack", "pack"], ["big", "big"], ["big", "pack"]]:
		var row := {"name": "two", "push": false, "fire": func(dir: Vector3):
			for i in 2:
				var attacker = [rogue, mini][i]
				if case[i] == "pack":
					attacker.hit_player.emit(10.0, dir)
				else:
					attacker.deal_big_hit(dir)}
		await _strike(row, Vector3.ZERO, Vector3.BACK)
		_t.eq("two attackers, a %s then a %s hit on one tick, land once" % case, _landed, 1)


# His own slag and his own charge, run by him in a real fight. The ball is held
# where each reaches it, rolling, until a blow lands.
func _check_brindle() -> void:
	_game.run.stage = 2
	_game.flow.enter_boss(Vector3(18.0, 0.0, 0.0))
	for i in 30:
		await physics_frame
	var boss = _game.ctx.boss
	_t.check("Brindle's fight starts", boss != null and boss.active())
	for case in [["slag", 2], ["charge", 3]]:
		for speed in SPEEDS:
			boss.jump_to_phase(case[1])
			var spot: Vector3
			var line: Vector3
			if case[0] == "slag":
				spot = boss.arena.point_at(PI, (Arena.RING_A.x + Arena.RING_A.y) * 0.5, 1.0)
				line = Arena.tangent(PI)
			else:
				spot = boss.arena.point_at(boss.arena.angle_of(boss.ship.global_position), CHARGE_SPOT_R, 1.2)
				line = _flat(spot - boss.ship.global_position).normalized()
			_game.run.advance(1.0)
			_game.run.hp = 100000.0
			_sources.clear()
			var frames := 0
			while frames < 1800 and not _sources.any(func(source: String) -> bool: return source.begins_with("brindle") or source == "crane"):
				Harness.put_ball(_game, spot, line * float(speed))
				await physics_frame
				frames += 1
			var before := _flat(line * float(speed))
			for i in MEASURE_TICKS:
				await physics_frame
			var after := _flat(_game.player.state.velocity)
			_t.check("Brindle's %s reaches a ball at %d m/s" % [case[0], speed], frames < 1800, "%d ticks, %s" % [frames, _sources])
			_t.check("Brindle's %s keeps 90%% of %d m/s and turns at most 25 degrees" % [case[0], speed],
				after.length() >= KEPT * speed and rad_to_deg(before.angle_to(after)) <= TURN_MAX_DEG,
				"%.1f m/s, %.1f degrees" % [after.length(), rad_to_deg(before.angle_to(after))])


# The Waking's marked blow, waited for on its own mark: it reaches a ball and leaves it its speed and line.
func _check_waking() -> void:
	_game.flow.enter_stage(4, Vector3.ZERO, false)
	_game.flow.enter_boss(Vector3.ZERO)
	for i in 30:
		await physics_frame
	var boss = _game.ctx.boss
	_t.check("the Waking's fight starts", boss != null and boss.active() and boss.has_method("coming_blow"))
	for speed in SPEEDS:
		_game.run.advance(1.0)
		_game.run.hp = 100000.0
		_sources.clear()
		var spot: Vector3 = boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + 1.0)
		var frames := 0
		while frames < 1800 and not _sources.any(func(source: String) -> bool: return source.begins_with("waking_")):
			var coming: Dictionary = boss.coming_blow()
			if not coming.is_empty():
				spot = coming.at + Vector3.UP
			Harness.put_ball(_game, spot, Vector3.RIGHT * float(speed))
			await physics_frame
			frames += 1
		if T.plant_active("--plant-waking-shove"):
			_game.player.add_external_accel(Vector3.BACK * 12.0 * Engine.physics_ticks_per_second)
		for i in MEASURE_TICKS:
			await physics_frame
		var after := _flat(_game.player.state.velocity)
		var turned := rad_to_deg(Vector3.RIGHT.angle_to(after))
		_t.check("the Waking's blow reaches a ball at %d m/s" % speed, frames < 1800, "%d ticks, %s" % [frames, _sources])
		_t.check("the Waking's blow keeps 90%% of %d m/s and turns at most 25 degrees" % speed,
			after.length() >= KEPT * speed and turned <= TURN_MAX_DEG, "%.1f m/s, %.1f degrees" % [after.length(), turned])


# The great ball on its round and in its fight, each in the real run, with a ball put in front of it a moment before they touch.
func _check_great_ball() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "beyond"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	Harness.start_run(_game)
	var flow: Flow = _game.flow
	flow.enter_stage(STONE_STAGE, Vector3.ZERO, false)
	var run: RunState = _game.run
	run.set_max_hp(100000.0)
	var events: GameEvents = _game.events
	var _e2 := events.player_blow.connect(func(blow: Dictionary) -> void: _sources.append(blow["source"]))
	var player: PlayerBall = _game.player
	player.set_frozen(false)
	var round_stone: GreatRound = _game.world.great_ball
	round_stone.go()
	for i in 120:
		await physics_frame
	await _check_stone("the great ball on its round", round_stone, func() -> Vector3: return round_stone.global_basis * round_stone.now.way)
	if T.plant_active("--plant-stone-stops") or T.plant_active("--plant-stone-asks-nobody"):
		return
	flow.enter_boss(Vector3(0, 0, 20))
	var bout: GreatBout = _game.ctx.boss.fight.bout
	for i in 30:
		await physics_frame
	await _check_stone("the great ball in its fight", bout, func() -> Vector3: return bout.global_basis * bout.way())


func _check_stone(name: String, stone: Node3D, way: Callable) -> void:
	if T.plant_active("--plant-stone-asks-nobody"):
		stone.set("lands", func() -> bool:
			var blown: RunState = _game.run
			var _r1 := blown.big_hit("great_ball")
			return true)
	if T.plant_active("--plant-stone-stops"):
		var struck: Signal = stone.get("pushed")
		var player: PlayerBall = _game.player
		var _e3 := struck.connect(func(_v: Vector3) -> void: player.set_velocity_now(Vector3.UP * 15.0, "great_ball"))
	var misses := 0
	var worst_kept := INF
	var worst_own := INF
	var refused := 0.0
	var paid := 0
	for speed in STONE_SPEEDS:
		for side in SIDES:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * side / SIDES)
			var row := await _meet_stone(stone, way, dir * speed, false)
			misses += 0 if row.hit else 1
			worst_kept = minf(worst_kept, _flat(row.after).length() / speed)
			# Whoever runs into it cannot keep their line.
			if dir.dot(way.call()) > -0.1:
				var after: Vector3 = row.after
				worst_own = minf(worst_own, after.dot(dir) / speed)
			row = await _meet_stone(stone, way, dir * speed, true)
			paid += 1 if row.hit else 0
			refused = maxf(refused, row.after.y)
	_t.eq("%s lands every time" % name, misses, 0)
	_t.check("%s keeps 90%% of a ball's speed" % name, worst_kept >= KEPT, "worst %.2f of it" % worst_kept)
	_t.check("%s leaves a ball its speed along its own way" % name, worst_own >= KEPT, "worst %.2f of it" % worst_own)
	_t.check("%s: a refused blow costs nothing and throws nobody" % name, paid == 0 and refused < 5.0, "%d paid, %.1f m/s up" % [paid, refused])


# In front of its middle and just near enough for a blow, not yet touching. With `refused` another big hit has just landed.
func _meet_stone(stone: Node3D, way: Callable, velocity: Vector3, refused: bool) -> Dictionary:
	Harness.put_ball(_game, _body_at(stone) + Vector3.UP * 200.0)
	_game.run.advance(1.0)
	_game.run.hp = 100000.0
	# On its round it is hit where it is fastest, so that nobody outruns it. A second is longer than its rest after a blow.
	if "path" in stone:
		var round_stone: GreatRound = stone
		var speeds := Array(round_stone.path.speeds)
		round_stone.clock = round_stone.path.times[speeds.find(speeds.max())] - 1.2
	else:
		var bout: GreatBout = stone
		bout.begin(GreatBout.GROOVE)
	for i in 90:
		var player: PlayerBall = _game.player
		player.reset_to(_body_at(stone) + Vector3.UP * 200.0, Vector3.ZERO)
		await physics_frame
	if refused:
		var run: RunState = _game.run
		var _claimed := run.claim_big_hit()
	_sources.clear()
	Harness.put_ball(_game, _body_at(stone) + way.call() * 9.6 + Vector3.UP * 0.5, velocity)
	for i in MEASURE_TICKS:
		await physics_frame
	return {"hit": _sources.has("great_ball"), "after": _game.player.state.velocity}


func _body_at(stone: Node3D) -> Vector3:
	var body: Node3D = stone.call("body")
	return body.global_position


func _spawn(kind: String) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy(kind, _spot + Vector3(60.0, 2.0, 60.0))
	enemy.set_physics_process(false)
	enemy.set_process(false)
	_mine.append(enemy)
	return enemy


func _clear_strays() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if enemy not in _mine:
			# Parked, not freed: the stage's own Warden has to stay alive.
			enemy.set_physics_process(false)
			enemy.global_position = _spot + Vector3(-80.0, 2.0, -80.0)


# Fires `row` at a ball moving at `velocity`; returns it before and after.
func _strike(row: Dictionary, velocity: Vector3, dir: Vector3) -> Array:
	_clear_strays()
	while not LandingBook.open():
		await physics_frame
	Harness.put_ball(_game, _spot, velocity)
	await physics_frame
	await physics_frame
	_game.run.advance(1.0)
	_game.run.hp = 100000.0
	var before: Vector3 = _game.player.state.velocity
	_landed = 0
	row["fire"].call(dir)
	if T.plant_active("--plant-raw-shove") and row["push"]:
		_game.player.add_external_accel(dir * 12.0 / (1.0 / Engine.physics_ticks_per_second))
	for enemy in _mine:
		if enemy is Node3D:
			enemy.global_position = _spot + Vector3(60.0, 2.0, 60.0)
	for i in MEASURE_TICKS:
		await physics_frame
	return [before, _game.player.state.velocity]


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _check_roster() -> void:
	for row in _roster():
		var misses := 0
		var worst_kept := INF
		var worst_turn := 0.0
		for speed in SPEEDS:
			for side in SIDES:
				var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * side / SIDES)
				var moved: Array = await _strike(row, Vector3.RIGHT * speed, dir)
				var before := _flat(moved[0])
				var after := _flat(moved[1])
				if _landed == 0:
					misses += 1
				worst_kept = minf(worst_kept, after.length() / before.length())
				worst_turn = maxf(worst_turn, rad_to_deg(before.angle_to(after)))
		_t.eq("%s lands every time" % row["name"], misses, 0)
		_t.check("%s keeps 90%% speed" % row["name"], worst_kept >= KEPT, "worst %.2f of it" % worst_kept)
		_t.check("%s turns the ball at most 25 degrees" % row["name"], worst_turn <= TURN_MAX_DEG, "worst %.1f" % worst_turn)
		if row["push"]:
			var thrown: Array = await _strike(row, Vector3.ZERO, Vector3.BACK)
			_t.check("%s still throws a stopped ball" % row["name"], _flat(thrown[1]).length() > 3.0, "%.1f m/s" % _flat(thrown[1]).length())


func _check_gap() -> void:
	for hz in [60, 90, 120]:
		var run: RunState = _game.run
		run.advance(1.0)
		var first: bool = run.big_hit("test")
		var waited := 0.0
		while waited + 1.0 / hz < 0.8 - 0.001:
			run.advance(1.0 / hz)
			waited += 1.0 / hz
		if T.plant_active("--plant-no-gap"):
			run.advance(1.0)
		var early: bool = run.big_hit("test")
		run.advance(1.0 / hz)
		var due: bool = run.big_hit("test")
		_t.check("%d Hz: a second big hit inside 0.8 s is refused" % hz, first and not early, "first %s, early %s" % [first, early])
		var _r2 := _t.check("%d Hz: the next one lands at 0.8 s" % hz, due)


func _check_refused_hit_does_not_push() -> void:
	var rogue = _spawn("rogue_crane")
	var row := {"name": "rogue sweep", "push": true, "fire": func(dir: Vector3) -> void:
		_game.run.claim_big_hit()
		rogue.deal_big_hit(Rogue.strike_push("sweep", dir))}
	var moved: Array = await _strike(row, Vector3.ZERO, Vector3.BACK)
	var _r3 := _t.check("a refused hit costs nothing and pushes nothing", _landed == 0 and _flat(moved[1]).length() < 1.0,
		"hits %d, speed %.1f" % [_landed, _flat(moved[1]).length()])


func _check_mending() -> void:
	var run = _game.run
	run.set_max_hp(100.0)
	for case in [[false, 6.0], [true, 0.0]]:
		run.hp = 50.0
		run.since_damage = 99.0
		run.advance(1.0, true, case[0])
		_t.near("a second of mending, big fight %s" % case[0], run.hp - 50.0, case[1] * run.max_hp / 100.0, 0.001)
	run.hp = 50.0
	var told: Array[Vector3] = []
	var hear := func(at: Vector3) -> void: told.append(at)
	run.mended.connect(hear)
	run.mend_piece(Vector3(1.0, 2.0, 3.0))
	_t.near("a piece knocked off gives back 25% of full health", run.hp, 75.0, 0.001)
	run.since_damage = 99.0
	run.advance(1.0, true, false)
	run.soften(5.0)
	run.hp = run.max_hp
	run.mend_piece()
	var _r4 := _t.eq("it says where it came from; mending by itself, a softened blow and a whole ball say nothing", told, [Vector3(1.0, 2.0, 3.0)] as Array[Vector3])
	run.mended.disconnect(hear)
	var _r5 := _t.check("no Warden and no boss is not a big fight", not _game.flow.big_fight_on())
