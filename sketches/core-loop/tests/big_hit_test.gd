extends SceneTree
# The rules every big marked hit shares. Each real attack is fired at a ball
# rolling 8, 14 and 24 m/s with its push from eight sides: the ball keeps its
# speed and line. Then the one-hit-per-0.8 s rule, mending in a big fight, and
# that a big hit looks apart from a pack hit.
# PLANT --plant-raw-shove -> [rogue sweep keeps 90% speed]
# PLANT --plant-no-gap -> [90 Hz: a second big hit inside 0.8 s is refused]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

const BOSS_PATH := "res://src/boss/boss.gd"
const SPEEDS := [8.0, 14.0, 24.0]
const SIDES := 8
const KEPT := 0.9
const TURN_MAX_DEG := 25.0
const MEASURE_TICKS := 2
# Every script that lands a big hit. A new one must join the roster below.
const HITTERS := ["boss/boss.gd", "boss/mind.gd", "boss/waking.gd", "combat/enemy.gd", "combat/miniboss.gd", "combat/rogue.gd", "combat/warden.gd", "core/run_state.gd"]

var _t := T.new("big_hit_test")
var _game
var _spot := Vector3.ZERO
var _landed := 0
var _mine: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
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
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 180:
		await physics_frame
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.run.set_max_hp(100000.0)
	_game.run.hp = 100000.0
	_game.events.player_hit.connect(func(_amount: float, _source: String): _landed += 1)
	_spot = _game.player.ball_position()
	_check_every_hitter_is_listed()
	await _check_roster()
	_check_gap()
	await _check_refused_hit_does_not_push()
	_check_mending()
	await _check_big_hit_reads_apart()
	await _check_warden_pulse()
	_game.free()
	quit(_t.verdict())


func _check_every_hitter_is_listed() -> void:
	var found: Array = []
	_scan("res://src", found)
	found.sort()
	_t.eq("every script that lands a big hit is in this test's list", found, HITTERS)


func _scan(dir: String, found: Array) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(sub), found)
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			var code := FileAccess.get_file_as_string(dir.path_join(file))
			if code.contains("deal_big_hit(") or code.contains("big_hit(source") or code.contains(".big_hit("):
				found.append(dir.path_join(file).trim_prefix("res://src/"))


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
	var boss_script := load(BOSS_PATH) as GDScript
	if boss_script.get_script_method_list().any(func(method: Dictionary): return method["name"] == "shove_ball"):
		var boss = boss_script.new()
		boss.ctx = _game.ctx
		_game.add_child(boss)
		boss.set_physics_process(false)
		boss.set_process(false)
		for move in [["charge", Rules.CHARGE_SHOVE_SIDE, 5.0], ["slag", Rules.SLAG_BOUNCE_OUT, Rules.SLAG_BOUNCE_UP]]:
			rows.append({"name": "Brindle %s" % move[0], "push": true, "fire": func(dir: Vector3):
				_game.run.big_hit("brindle_%s" % move[0])
				boss.shove_ball("brindle_%s" % move[0], dir * float(move[1]) + Vector3.UP * float(move[2]))})
	else:
		print("PENDING: %s has no public shove_ball, so Brindle's pushes are not measured here" % BOSS_PATH)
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
		await _strike(row, Vector3.RIGHT * 20.0, Vector3.BACK)
		seen[case] = {"band": juice.vfx.edge.band_fraction(), "shards": int(juice.vfx.spawned.get("burst_debris", 0)) - shards}
	juice.set_reduced_motion(false)
	_t.check("a big hit flashes a wider edge than a pack hit", seen["big"]["band"] > seen["pack"]["band"], str(seen))
	_t.check("a big hit throws armour shards and a pack hit none", seen["big"]["shards"] > 0 and seen["pack"]["shards"] == 0, str(seen))
	_t.check("reduced motion keeps the shards still", seen["big, reduced motion"]["shards"] == 0, str(seen))


# The Warden's own pulse, run by the Warden: it must reach a rolling ball, and
# neither its blow nor its lift may cost speed.
func _check_warden_pulse() -> void:
	var warden = _spawn("warden")
	warden.collision_layer = 0
	warden.collision_mask = 0
	for speed in SPEEDS:
		_clear_strays()
		warden.set_physics_process(true)
		_game.run.advance(1.0)
		_game.run.hp = 100000.0
		_landed = 0
		var before: Vector3 = Vector3.RIGHT * float(speed)
		var frames := 0
		# This stage hangs its Warden on the dam wall, so the ball is held on the
		# ground under its core.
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
		var run = _game.run
		run.advance(1.0)
		var first: bool = run.big_hit("test")
		var waited := 0.0
		while waited + 1.0 / hz < DamageRule.BIG_HIT_GAP_S - 0.001:
			run.advance(1.0 / hz)
			waited += 1.0 / hz
		if T.plant_active("--plant-no-gap"):
			run.advance(1.0)
		var early: bool = run.big_hit("test")
		run.advance(1.0 / hz)
		var due: bool = run.big_hit("test")
		_t.check("%d Hz: a second big hit inside 0.8 s is refused" % hz, first and not early, "first %s, early %s" % [first, early])
		_t.check("%d Hz: the next one lands at 0.8 s" % hz, due)


func _check_refused_hit_does_not_push() -> void:
	var rogue = _spawn("rogue_crane")
	var row := {"name": "rogue sweep", "push": true, "fire": func(dir: Vector3):
		_game.run.claim_big_hit()
		rogue.deal_big_hit(Rogue.strike_push("sweep", dir))}
	var moved: Array = await _strike(row, Vector3.ZERO, Vector3.BACK)
	_t.check("a refused hit costs nothing and pushes nothing", _landed == 0 and _flat(moved[1]).length() < 1.0,
		"hits %d, speed %.1f" % [_landed, _flat(moved[1]).length()])


func _check_mending() -> void:
	var run = _game.run
	run.set_max_hp(100.0)
	for case in [[false, 6.0], [true, 3.0]]:
		run.hp = 50.0
		run.since_damage = 99.0
		run.advance(1.0, true, case[0])
		_t.near("a second of mending, big fight %s" % case[0], run.hp - 50.0, case[1] * run.max_hp / 100.0, 0.001)
	run.hp = 50.0
	run.mend_piece()
	_t.near("a piece knocked off gives back 15% of full health", run.hp, 50.0 + run.max_hp * DamageRule.PIECE_MEND_SHARE, 0.001)
	_t.check("no Warden and no boss is not a big fight", not _game.flow.big_fight_on())
