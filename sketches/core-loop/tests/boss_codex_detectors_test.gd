extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

# The twelve boss codex rows on the default table. All twelve are declared once the game
# is ready. The Waking (world two): the first broken floor fires waking_floor_drop and the second
# waking_floor_chain; a slam right after a landing fires waking_breach_slam and a late one does not;
# a slam straight off the rim bank fires waking_lip_drop; being up on the bank for the jaws, a slab
# and the broom fires waking_wall_home; the broom throwing a fitter out fires plate_drop; the great
# bolt fires waking_final_floor. The Mind (world three): a hand that lands on the ball fires no
# mind_lane and one the ball leaves does; in the glove phase a covered blow fires no mind_plate and a clear one does; a
# fallen weight fires mind_split_lane; a blow from behind the last glove fires mind_rush.
#
# Evidence limit: slams are slammed emits, not dives; leaves are made ready by the test; the
# ball is placed by the test, not steered.

const STATE_FRAMES := 90 * 10
const CHUNK_FRAMES := 90 * 10
const LATE_FRAMES := 90 * 3 + 5

var _t := T.new("boss_codex_detectors_test")
var _game


func _initialize() -> void:
	# These tests pin mechanics with a smash-per-frame TARGET hit, not the fight's length: the PHASE_MIN_SECONDS
	# hold (waking.gd, mind.gd; tests/boss_phase_hold_test.gd) is multiplied out.
	ChallengeDials.set_overrides({"waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0], "mind.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]})
	_game = Game.new()
	_game.table = "park"
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_declared()
	Harness.boot(_game)
	await _waking()
	await _mind()
	_game.free()
	quit(_t.verdict())


func _found(id: String) -> bool:
	return id in _game.ctx.codex.discovered_this_run()


func _declared() -> void:
	var listed := {}
	for entry in _game.ctx.codex.entries(CodexEntries.CATEGORY):
		listed[entry["id"]] = true
	var missing: Array = CodexEntries.all().map(func(e): return e["id"]).filter(func(id): return not listed.has(id) and not id in CodexEntries.DETECTOR_PENDING)
	_t.check("all 14 boss rows declared at game ready, less those no fight reports yet", CodexEntries.all().size() == 14 and missing.is_empty(), "missing %s" % str(missing))


# --- The Waking --------------------------------------------------------------------------

func _waking() -> void:
	var game = _game
	Harness.enter_world(game, 2)
	var mod = Harness.module(game, 2)
	if not _t.check("world 2 module is the Waking", mod != null and mod.get_script() == Waking, "module %s" % mod):
		return
	var f = mod.floors
	_t.check("no floor-drop row before a floor drops", not _found(CodexEntries.WAKING_FLOOR_DROP), "early")
	await _bank_until(mod, func(): return mod.outlasted().has("bite"))
	_t.check("one blow outlasted on the bank is not the whole wall", not _found(CodexEntries.WAKING_WALL_HOME), str(mod.outlasted()))
	# The last whole plate, cracked, is the one that gives: another one is gone before it.
	f.leaves[4] = f.TORN
	f.leaves[0] = f.CRACK
	f.hump = f.target(0)
	if not await _break(mod, 0):
		return
	_t.check("floor drop fires waking_floor_drop", _found(CodexEntries.WAKING_FLOOR_DROP), str(game.ctx.codex.discovered_this_run()))
	_t.check("one broken floor fires no chain", not _found(CodexEntries.WAKING_FLOOR_CHAIN), "early")
	for i in LATE_FRAMES:
		await physics_frame
	await _slam(mod, 1)
	_t.check("a slam three seconds after landing fires no knock", f.leaves[1] != f.WHOLE and not _found(CodexEntries.WAKING_BREACH_SLAM), str(f.leaves))
	_t.check("a slam from the floor is not one off the bank", not _found(CodexEntries.WAKING_LIP_DROP), "early")
	f.repairs.assign([3])
	f.leaves[3] = f.TORN
	f.fitted = 11.9
	await _bank_until(mod, func(): return mod.outlasted().has("fall"))

	f.repairs.assign([0, 1, 2, 3, 4])
	for i in 5:
		f.leaves[i] = f.TORN
	if not await _break(mod, 0):
		return
	_t.check("the second broken floor fires waking_floor_chain", _found(CodexEntries.WAKING_FLOOR_CHAIN), "")
	await _slam(mod, 2)
	_t.check("a slam right after landing fires waking_breach_slam", _found(CodexEntries.WAKING_BREACH_SLAM), "%s" % [f.leaves])
	_t.check("no crew row before the broom came", not _found("plate_drop"), "early")
	await _bank_until(mod, func(): return f.swept > 0 and mod.outlasted().has("broom"))
	_t.check("the broom throws a fitter out and fires plate_drop", f.swept > 0 and _found("plate_drop"), "swept %d" % f.swept)
	_t.check("jaws, slab and broom outlasted on the bank fire waking_wall_home", _found(CodexEntries.WAKING_WALL_HOME), str(mod.outlasted()))
	await _slam(mod, 4, true)
	_t.check("a slam straight off the bank fires waking_lip_drop", _found(CodexEntries.WAKING_LIP_DROP), "%s" % [f.leaves])

	f.swept = 5
	f.leaves[3] = f.TORN
	if not await _break(mod, 3):
		return
	_t.check("no final-floor row before the kill", not _found(CodexEntries.WAKING_FINAL_FLOOR), "early")
	mod.seat_bolt()
	# The last scene is longer than one wait: the bolt, the silence, the knock, the line.
	for part in 2:
		await _until(func(): return _found(CodexEntries.WAKING_FINAL_FLOOR))
	_t.check("the great bolt fires waking_final_floor", _found(CodexEntries.WAKING_FINAL_FLOOR) and not mod.active(), "state %s" % mod.state)
	await _until(func(): return game.flow.state_name() != "boss")


func _over(mod, i: int, up := 1.0) -> Vector3:
	var at: Vector3 = mod.arena_center() + mod.floors.target(i)
	at.y = mod.ground_height_at(mod.arena_center()) + up
	return at


# The ball stays up on the rim bank until the fight has gone past it.
func _bank_until(mod, done: Callable) -> void:
	for frame in STATE_FRAMES * 2:
		if done.call():
			return
		var at: Vector3 = mod.arena_center() + Vector3.BACK * 34.0
		at.y = mod.ground_height_at(at) + 1.0
		_game.player.reset_to(at, Vector3.ZERO)
		await physics_frame


# One slam on a leaf, from a roll on the deck or straight from the bank.
func _slam(mod, i: int, off_bank := false) -> void:
	if off_bank:
		var at: Vector3 = mod.arena_center() + Vector3.BACK * 34.0
		at.y = mod.ground_height_at(at) + 1.6
		_game.player.reset_to(at, Vector3.BACK * 4.0)
		for frame in 90:
			await physics_frame
			if mod.off_bank():
				break
		_game.player.reset_to(_over(mod, i, 6.0), Vector3.ZERO)
	else:
		_game.player.reset_to(_over(mod, i), Vector3.ZERO)
		for frame in 60:
			await physics_frame
			if _game.player.state.grounded and not mod.falling():
				break
	_game.ctx.events.slammed.emit(_over(mod, i, 0.0), 1.0, 1.0)
	await physics_frame
	await physics_frame


# Slams the leaf that is ready and waits until the ball stands on the next floor.
func _break(mod, i: int) -> bool:
	var floor_now: int = mod.phase
	await _slam(mod, i)
	for frame in CHUNK_FRAMES:
		if mod.phase == floor_now + 1 and not mod.falling():
			break
		await physics_frame
	return _t.eq("floor %d broken" % floor_now, mod.phase, floor_now + 1)


# --- The Mind ----------------------------------------------------------------------------

func _mind() -> void:
	var game = _game
	Harness.enter_world(game, 3)
	var mod = Harness.module(game, 3)
	if not _t.check("world 3 module is the Mind", mod != null and mod.get_script().resource_path.ends_with("mind.gd"), "module %s" % mod):
		return
	game.run.set_max_hp(100000.0)
	var landed := await _hand(mod, false)
	_t.check("a hand that lands fires no mind_lane", landed["landed"] and not _found(CodexEntries.MIND_LANE), "landed %s" % landed["landed"])
	var dodged := await _hand(mod, true)
	_t.check("a dodged hand fires mind_lane", dodged["aimed"] and not dodged["landed"] and _found(CodexEntries.MIND_LANE),
			"aimed %s, landed %s" % [dodged["aimed"], dodged["landed"]])

	mod.jump_to_phase(2)
	await _until(func(): return mod.guard_open())
	mod.guard.cover = MindGuard.TOP
	_strike(mod, "slam", MindGuard.OVER + 1.0)
	_t.check("a blow the gloves cover fires no mind_plate", not _found(CodexEntries.MIND_PLATE), "cover %s" % mod.guard.cover)
	_strike(mod, "ram", MindGuard.OVER + 1.0)
	_t.check("nor does a ram that comes in above them", not _found(CodexEntries.MIND_PLATE), "cover %s" % mod.guard.cover)
	_strike(mod, "ram", 1.0)
	_t.check("a blow by the clear way fires mind_plate", _found(CodexEntries.MIND_PLATE), "cover %s" % mod.guard.cover)

	mod.jump_to_phase(3)
	_t.check("the third phase alone fires no mind_split_lane", not _found(CodexEntries.MIND_SPLIT_LANE))
	mod.room.weight_fell.emit(mod.pad.global_position)
	_t.check("a fallen weight fires mind_split_lane", _found(CodexEntries.MIND_SPLIT_LANE))

	mod.jump_to_phase(4)
	_t.check("the last phase alone fires no mind_rush", not _found(CodexEntries.MIND_RUSH))
	var frames := 0
	while not _found(CodexEntries.MIND_RUSH) and frames < CHUNK_FRAMES:
		Harness.hit(mod)
		frames += 1
		await physics_frame
	_t.check("a blow from behind the last glove fires mind_rush", _found(CodexEntries.MIND_RUSH), "%d frames" % frames)


# `up` is how high over the deck the ball is at the blow: the Mind counts a ram above its gloves as one over the top.
func _strike(mod, kind: String, up: float) -> void:
	_hold(_beside(mod, up))
	var body = Harness.target(mod)
	var result: Dictionary = body.judge_hit(kind, 9999.0, kind != "ram", 3)
	body.on_struck(kind, String(result.get("part", "")), result)


# Holds the ball still until the clock marks a line through it, then keeps it there or carries it off the line until the
# mark is gone. Returns the mark's record.
func _hand(mod, dodge: bool) -> Dictionary:
	var center: Vector3 = mod.pad.global_position
	var home := _beside(mod, 2.0)
	var spot := home
	await _until(func():
		_hold(home)
		return mod.attacks.is_empty())
	await _until(func():
		_hold(home)
		return not mod.attacks.is_empty())
	if mod.attacks.is_empty():
		return {"aimed": false, "landed": false}
	var mark: Dictionary = mod.attacks[-1]
	if dodge:
		spot = Vector3(center.x + 18.0, home.y, center.z)
	await _until(func():
		_hold(spot)
		return not mark in mod.attacks)
	return mark


func _beside(mod, up: float) -> Vector3:
	return Vector3(mod.pad.global_position.x, mod._top() + up, mod.pad.global_position.z + 18.0)


func _hold(at: Vector3) -> void:
	_game.ctx.player.reset_to(at, Vector3.ZERO)
	_game.ctx.player.body().global_position = at


func _until(done: Callable) -> void:
	var frames := 0
	while not done.call() and frames < STATE_FRAMES:
		frames += 1
		await physics_frame
