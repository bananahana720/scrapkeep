extends SceneTree
# guards: tools/bot_slam.gd step _dry _crowd_at _at_warden
# guards: tools/bot_driver.gd air_is_taken
# smoke: fixed-fps=90 timeout=120s

# Rule: the test robots slam in an ordinary fight (tools/bot_slam.gd). The robot drives the real ball over the flat yard
# towards its own goal, and what counts is the game's own slam event and who stood in the slam's reach at the landing.
#   crowd      two machines stand beside the way: it jumps and lands a slam with one of them in reach
#   off        the same with the hand switched off: no slam
#   one        one machine, a gun that needs no pressure: not worth a jump
#   dry, full  one machine and a gun that runs on pressure: a slam when it is empty, none while it is full
#   traversal  a robot that measures ways never slams
# Then the hand alone is asked, all in one tick, with the ball in the air above two machines (_in_the_air):
#   free       nothing else wants the air and the Warden is just out of range: it slams
#   the rest   one thing at a time speaks against it: a Warden near by, or one of the reasons in BotDriver.air_is_taken().
#              The keys stay as they were, and once that one thing is gone the same hand slams. A Warden on a mount is a
#              reason only between the first blow and its fall.

const Game := preload("res://src/game.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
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
const EXPECTED_CHECKS := 43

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


# The yard with rising air over the place where the hand is asked.
class RisingMap extends YardMap:
	var contraptions: Array[Dictionary] = [{"kind": "thermal", "at": START, "radius": 6.0}]


# The yard has no Warden. This stands where one would.
class WardenStandIn extends Node3D:
	var mount_driver: RefCounted = null


# A robot that can be put in the middle of something. Gives back what was there before.
class PosedDriver extends BotDriver:
	func pose(state: Dictionary) -> Dictionary:
		var before := {}
		for member: String in state:
			before[member] = get(member)
			set(member, state[member])
		return before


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
	await _in_the_air()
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


func _in_the_air() -> void:
	var player := _player()
	player.source = BotDriver.new(_game, "skipper", 1).source
	player.kit.set_on("glide", true)
	var middle: Vector3 = _terrain().drop_point(START.x, START.y, 1.05)
	await _stand(middle, Vector3.RIGHT, 2)
	player.reset_to(middle + Vector3.UP * UP_M)
	await physics_frame
	await physics_frame
	var climb: Array[Vector3] = [middle]
	var fights := {"warden_engaged_s": 1.0}
	var broken := {"warden_engaged_s": 1.0, "warden_broken_s": 2.0}
	_asks("free", {"slams": true})
	_asks("Warden near", {"warden_m": WARDEN_NEAR_M})
	_asks("jump pressed", {"press": {"jump_pressed": true}})
	_asks("jump held", {"hold": {"jump_held": true}})
	_asks("brake held", {"hold": {"brake_held": true}})
	_asks("recovering", {"pose": {"_fight_phase": "recover"}})
	_asks("climbing", {"pose": {"_fight_climb": climb}})
	_asks("walls ignored", {"pose": {"_ignore_walls": true}})
	_asks("offers open", {"pose": {"_offers": [{}]}})
	_asks("plate ahead", {"pose": {"_plate_hand": {"rect": Rect2()}}})
	_asks("rising air", {"map": RisingMap.new()})
	_asks("mounted Warden fights", {"mounted": true, "pose": {"_note": fights}})
	_asks("mounted Warden not engaged", {"mounted": true, "slams": true})
	_asks("mounted Warden broken", {"mounted": true, "pose": {"_note": broken}, "slams": true})
	_asks("Warden without a mount fights", {"pose": {"_note": fights}, "slams": true})


# What a new slam hand does to the keys with one thing set up, and, where it stands down, once that thing is gone.
func _asks(label: String, row: Dictionary) -> void:
	var stick := {"move": Vector2(0.0, 1.0)}
	var slam := [{}, stick.merged({"brake_held": true})]
	var press: Dictionary = row.get("press", {})
	var hold: Dictionary = stick.merged(row.get("hold", {}))
	var slams: bool = row.get("slams", false)
	var ball := _player().ball_position()
	var terrain := _terrain()
	var map := terrain.map()
	var warden := WardenStandIn.new()
	_game.add_child(warden)
	warden.global_position = ball + Vector3.BACK * float(row.get("warden_m", WARDEN_FAR_M))
	if row.has("mounted"):
		warden.mount_driver = RefCounted.new()
	_flow().warden = warden
	terrain.maps[terrain.stage - 1] = row.get("map", map)
	var hand := BotSlam.new()
	var driver := PosedDriver.new(_game, "skipper", 1)
	var before := driver.pose(row.get("pose", {}))
	var first := _keys_after(hand, driver, press, hold)
	terrain.maps[terrain.stage - 1] = map
	warden.global_position = ball + Vector3.BACK * WARDEN_FAR_M
	var _posed := driver.pose(before)
	var then := slam if slams else _keys_after(hand, driver, {}, stick)
	_flow().warden = null
	warden.queue_free()
	_check("in the air, %s: %s" % [label, "slams" if slams else "stands down, then slams"],
		not _player().state.grounded and first == (slam if slams else [press, hold]) and then == slam, "%s, then %s" % [first, then])


func _keys_after(hand: BotSlam, driver: BotDriver, press: Dictionary, hold: Dictionary) -> Array:
	driver.source.press = press.duplicate()
	driver.source.hold = hold.duplicate()
	hand.step(driver, 1.0 / Engine.physics_ticks_per_second)
	return [driver.source.press, driver.source.hold]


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
