extends SceneTree
# smoke: fixed-fps=90 timeout=120s

# Rule: the test robots slam in an ordinary fight (tools/bot_slam.gd). The robot drives the real ball over the flat yard
# towards its own goal, and what counts is the game's own slam event and who stood in the slam's reach at the landing.
#   crowd      two machines stand beside the way: it jumps and lands a slam with one of them in reach
#   off        the same with the hand switched off: no slam
#   one        one machine, a gun that needs no pressure: not worth a jump
#   dry, full  one machine and a gun that runs on pressure: a slam when it is empty, none while it is full
#   traversal  a robot that measures ways never slams
# Then the hand alone is asked once, with the ball held in the air above two machines:
#   free       nothing else wants the air and the Warden is just out of range: it slams, so the next three can
#   warden     the same place with the Warden near, and no target named: no slam
#   jump       another hand has chosen a jump, or holds one, in this tick: its keys stay as they were, and no slam

const Game := preload("res://src/game.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const Combat := preload("res://src/combat/combat.gd")
const Enemy := preload("res://src/combat/chaser.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Terrain := preload("res://src/world/terrain.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const BotSlam := preload("res://tools/bot_slam.gd")
const T := preload("res://tests/support/t.gd")
const EXPECTED_CHECKS := 32

const RATES := [60, 90]
const START := Vector2(0.0, -62.0)
const AHEAD_M := 24.0
const BESIDE_M := 3.5
const ROLL := 12.0
const WATCH_S := 1.8
const SETTLE_TICKS := 45
const UP_M := 4.0
const WARDEN_NEAR_M := 12.0
const WARDEN_FAR_M := 16.0
const HP := 1000000.0


# The yard's flat ground without its command line flag.
class YardGame extends Game:
	func _chosen_table() -> Variant:
		return YardTable


var _t := T.new("bot_slam_test")
var _game: YardGame
var _robots := {}
var _foes: Array[Enemy] = []
var _landings: Array[Dictionary] = []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	await _boot("runner_gunner", {"crowd": "skipper", "off": "skipper", "one": "skipper", "traversal": "traversal"})
	_check("the first pilot's gun needs no pressure", _pressure_row() == null)
	for hz: int in RATES:
		await _slams("crowd", hz, 2)
		await _stays_down("off", hz, 2)
		await _stays_down("one", hz, 1)
		await _stays_down("traversal", hz, 2)
	await _asked_in_the_air()
	await _boot("tally", {"dry": "skipper", "full": "skipper"})
	_check("the second pilot's gun runs on pressure", _pressure_row() != null)
	for hz: int in RATES:
		await _slams("dry", hz, 1)
		await _stays_down("full", hz, 1)
	_same("check count", _t.checks, EXPECTED_CHECKS)
	await _close()
	quit(_t.verdict())


# The robots hold the game, so both go: what is left at the exit is an error line, and that is a red test.
func _close() -> void:
	_robots.clear()
	_foes.clear()
	_game.queue_free()
	_game = null
	for i in 3:
		await process_frame


func _check(label: String, ok: bool, detail := "") -> void:
	var _ok := _t.check(label, ok, detail)


func _same(label: String, got: Variant, want: Variant) -> void:
	_check(label, got == want, "%s, not %s" % [got, want])


func _flow() -> Flow:
	return _game.flow


func _run_state() -> RunState:
	return _game.run


func _player() -> PlayerBall:
	return _game.player


func _terrain() -> Terrain:
	return _game.ctx.terrain


func _abilities() -> AbilityState:
	return _player().abilities


# A new run of one pilot on the yard, with a fresh robot for every case: each hears the stage start, as in a real run.
func _boot(pilot: String, cases: Dictionary) -> void:
	if _game != null:
		_game.queue_free()
		await physics_frame
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	_robots.clear()
	for label: String in cases:
		for hz: int in RATES:
			var robot := BotDriver.new(_game, cases[label], 1)
			robot.slam_hand_enabled = label != "off"
			robot.wire()
			_robots["%s %d" % [label, hz]] = robot
	_game.ctx.calm = true
	_flow().store = null
	var shop: Node = _game.workshop()
	shop.set("armed", false)
	var _launched: Variant = _flow().launch_from_title(ClassDef.by_id(pilot))
	_game.cover_park(false)
	while not _flow().in_stage() or not _terrain().is_ready(_run_state().stage):
		await physics_frame
	for i in SETTLE_TICKS:
		await physics_frame
	_same("%s rolls" % pilot, _run_state().class_id(), pilot)
	var events: GameEvents = _game.events
	var _joined := events.slammed.connect(_on_slammed)


func _pressure_row() -> Variant:
	return _abilities().cap(AbilityState.WEAPON, "pressure", null)


func _on_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	var gaps := _foes.map(func(foe: Node3D) -> float: return foe.global_position.distance_to(at))
	_landings.append({"near": gaps.min(), "reach": _player().slam_radius()})


func _slams(label: String, hz: int, count: int) -> void:
	var seen: Dictionary = await _play(label, hz, count)
	_check("%s at %d Hz: the robot leaves the ground and slams" % [label, hz], seen["air_s"] > 0.0 and not _landings.is_empty(), str(seen))
	_check("%s at %d Hz: a machine stands in the slam's reach at the landing" % [label, hz],
		not _landings.is_empty() and _landings[0]["near"] <= _landings[0]["reach"], str(_landings))


func _stays_down(label: String, hz: int, count: int) -> void:
	var seen: Dictionary = await _play(label, hz, count)
	_check("%s at %d Hz: the ball comes as near as a slam reaches" % [label, hz], seen["nearest"] < _player().slam_radius(), str(seen))
	_check("%s at %d Hz: no slam" % [label, hz], _landings.is_empty(), str(_landings))


func _asked_in_the_air() -> void:
	var stick := {"move": Vector2(0.0, 1.0)}
	var slam := stick.merged({"brake_held": true})
	await _asks("free", WARDEN_FAR_M, {}, stick, slam)
	await _asks("warden", WARDEN_NEAR_M, {}, stick, stick)
	await _asks("jump pressed", WARDEN_FAR_M, {"jump_pressed": true}, stick, stick)
	var held := stick.merged({"jump_held": true})
	await _asks("jump held", WARDEN_FAR_M, {}, held, held)


# The keys of a new robot after its slam hand had one tick, with the ball in the air between two machines.
func _asks(label: String, warden_m: float, press: Dictionary, hold: Dictionary, want: Dictionary) -> void:
	var player := _player()
	player.source = BotDriver.new(_game, "skipper", 1).source
	var middle: Vector3 = _terrain().drop_point(START.x, START.y, 1.05)
	await _stand(middle, Vector3.RIGHT, 2)
	player.reset_to(middle + Vector3.UP * UP_M)
	await physics_frame
	await physics_frame
	var ball := player.ball_position()
	# The yard has no Warden. Something stands in for it just while the hand looks.
	var warden := Node3D.new()
	_game.add_child(warden)
	warden.global_position = ball + Vector3.BACK * warden_m
	_flow().warden = warden
	var driver := BotDriver.new(_game, "skipper", 1)
	driver.source.press = press.duplicate()
	driver.source.hold = hold.duplicate()
	BotSlam.new().step(driver, 1.0 / Engine.physics_ticks_per_second)
	_flow().warden = null
	var keys := [driver.source.press, driver.source.hold]
	_check("%s in the air: the keys after the slam hand" % label, not player.state.grounded and keys == [press, want],
		"up %.1f m, warden %.1f m, keys %s, want %s" % [ball.y - middle.y, warden.global_position.distance_to(ball), keys, [press, want]])
	warden.queue_free()


# One robot rolls at its goal for a few seconds, past machines that stand still beside the way.
func _play(label: String, hz: int, count: int) -> Dictionary:
	Engine.physics_ticks_per_second = hz
	var player := _player()
	_game.ctx.calm = true
	var driver: BotDriver = _robots["%s %d" % [label, hz]]
	player.source = driver.source
	_run_state().set_max_hp(HP)
	_run_state().hp = HP
	var goal: Vector3 = _game.flow.beacon.global_position
	if driver.policy == "skipper" and is_instance_valid(_game.flow.warden):
		goal = _game.flow.warden.global_position
	var from: Vector3 = _terrain().drop_point(START.x, START.y, 1.05)
	var way := (goal - from).slide(Vector3.UP).normalized()
	var aside := way.cross(Vector3.UP)
	await _stand(from + way * AHEAD_M, aside, count)
	player.reset_to(from, way * ROLL)
	_abilities().refill()
	if label == "dry":
		var _spent := _abilities().spend(AbilityState.WEAPON, _abilities().pressure_of(AbilityState.WEAPON))
	_landings.clear()
	var seen := {"air_s": 0.0, "nearest": INF, "slam_s": -1.0}
	for tick in roundi(WATCH_S * hz):
		if label == "full":
			_abilities().refill()
		var _over := driver.tick(1.0 / hz)
		await physics_frame
		if not player.state.grounded:
			seen["air_s"] += 1.0 / hz
		for foe in _foes:
			seen["nearest"] = minf(seen["nearest"], foe.global_position.distance_to(player.ball_position()))
		if seen["slam_s"] < 0.0 and not _landings.is_empty():
			seen["slam_s"] = float(tick + 1) / hz
	return seen


# Machines that stand still on both sides of a place, in the room of those from the case before.
func _stand(middle: Vector3, aside: Vector3, count: int) -> void:
	for enemy: Node in get_nodes_in_group("enemy"):
		if enemy != _flow().warden:
			enemy.queue_free()
	_foes.clear()
	await physics_frame
	for i in count:
		var at := middle + aside * BESIDE_M * (1.0 if i == 0 else -1.0)
		at.y = _terrain().height(at.x, at.z) + 1.2
		var combat: Combat = _game.combat
		var foe: Enemy = combat.spawn_enemy("chaser", at)
		foe.set_physics_process(false)
		foe.max_hp = HP
		foe.hp = HP
		_foes.append(foe)
