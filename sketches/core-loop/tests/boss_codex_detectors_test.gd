extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

# The twelve boss codex rows on the default table. All twelve are declared once the game
# is ready. The Waking (world two) is struck through the module harness's TARGET hit, one
# chunk at a time: the first floor drop fires waking_floor_drop; a slam three seconds after
# a drop fires no breach slam; slams right after the second and third drops fire
# waking_breach_slam, then waking_floor_chain on the second distinct floor; the kill fires
# waking_final_floor. The Mind (world three): a hand that lands on the ball fires no
# mind_lane and one the ball leaves does; in the glove phase a covered blow fires no mind_plate and a clear one does; a
# fallen weight fires mind_split_lane; a blow from behind the last glove fires mind_rush.
#
# Evidence limit: slams and strikes are enemy_struck emits, not ball contacts; hits are
# TARGET calls; the ball is placed by the test, not steered.

const STATE_FRAMES := 90 * 10
const CHUNK_FRAMES := 90 * 10
const DROP_FRAMES := int(Waking.FLOOR_WARN * 90.0) + 30
const LATE_FRAMES := 90 * 3 + 5

var _t := T.new("boss_codex_detectors_test")
var _game


func _initialize() -> void:
	# These tests pin mechanics with a smash-per-frame TARGET hit, not the fight's length: the PHASE_MIN_SECONDS
	# hold (waking.gd, mind.gd; tests/boss_phase_hold_test.gd) is multiplied out.
	ChallengeDials.set_overrides({"waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0], "mind.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]})
	_game = Game.new()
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
	_t.check("no floor-drop row before a floor drops", not _found(CodexEntries.WAKING_FLOOR_DROP), "early")
	if not await _drop(mod, 1):
		return
	_t.check("floor drop fires waking_floor_drop", _found(CodexEntries.WAKING_FLOOR_DROP), str(game.ctx.codex.discovered_this_run()))

	for i in LATE_FRAMES:
		await physics_frame
	var late: float = mod.clock - mod._dropped_at
	_t.check("a slam %.2f s after a drop fires no breach slam" % late, late >= 3.0 and _slam(mod) and not _found(CodexEntries.WAKING_BREACH_SLAM),
			"found %s" % _found(CodexEntries.WAKING_BREACH_SLAM))

	if not await _drop(mod, 2):
		return
	_slam(mod)
	_t.check("a slam right after a drop fires waking_breach_slam", _found(CodexEntries.WAKING_BREACH_SLAM), "floor %d" % mod.floors.current_floor())
	_t.check("one breach floor fires no chain", not _found(CodexEntries.WAKING_FLOOR_CHAIN), str(mod._breach_floors.keys()))

	if not await _drop(mod, 3):
		return
	_slam(mod)
	_t.check("breach slams on two floors fire waking_floor_chain", _found(CodexEntries.WAKING_FLOOR_CHAIN), str(mod._breach_floors.keys()))
	_t.check("no final-floor row before the kill", not _found(CodexEntries.WAKING_FINAL_FLOOR), "early")

	var frames := 0
	while Harness._alive(Harness.target(mod)) and frames < CHUNK_FRAMES:
		Harness.hit(mod)
		frames += 1
		await physics_frame
	_t.check("the kill fires waking_final_floor", _found(CodexEntries.WAKING_FINAL_FLOOR) and not Harness._alive(Harness.target(mod)),
			"frames %d, floor %d" % [frames, mod.floors.current_floor()])
	await _until(func(): return game.flow.state_name() != "boss")


# Hit until one chunk breaks, then wait for its floor body to go. Returns whether n floors fell.
func _drop(mod, n: int) -> bool:
	var chunks: int = mod.warden.chunks_left()
	var frames := 0
	while mod.warden.chunks_left() == chunks and frames < CHUNK_FRAMES:
		Harness.hit(mod)
		frames += 1
		await physics_frame
	frames = 0
	while mod._floor_bodies.size() > mod.floors.floor_count() - n and frames < DROP_FRAMES:
		frames += 1
		await physics_frame
	return _t.eq("floor %d dropped" % n, mod._floor_bodies.size(), mod.floors.floor_count() - n)


func _slam(mod) -> bool:
	_game.ctx.events.enemy_struck.emit(mod.warden, "slam", 1.0)
	return true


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
	_strike(mod, "ram" if mod.guard.cover == "sides" else "slam")
	_t.check("a blow the gloves cover fires no mind_plate", not _found(CodexEntries.MIND_PLATE), "cover %s" % mod.guard.cover)
	_strike(mod, "slam" if mod.guard.cover == "sides" else "ram")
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


func _strike(mod, kind: String) -> void:
	var body = Harness.target(mod)
	var result: Dictionary = body.judge_hit(kind, 9999.0, kind != "ram", 3)
	body.on_struck(kind, String(result.get("part", "")), result)


# Holds the ball still until the clock marks a line through it, then keeps it there or carries it off the line until the
# mark is gone. Returns the mark's record.
func _hand(mod, dodge: bool) -> Dictionary:
	var center: Vector3 = mod.pad.global_position
	var home := Vector3(center.x, mod._top() + 2.0, center.z + 18.0)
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


func _hold(at: Vector3) -> void:
	_game.ctx.player.reset_to(at, Vector3.ZERO)
	_game.ctx.player.body().global_position = at


func _until(done: Callable) -> void:
	var frames := 0
	while not done.call() and frames < STATE_FRAMES:
		frames += 1
		await physics_frame
