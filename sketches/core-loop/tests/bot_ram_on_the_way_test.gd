# smoke: fixed-fps=90 timeout=180s
# slow: it waits out the robot's own clocks, 12 s of chase and 20 s of rest
extends SceneTree
# guards: tools/bot_driver.gd _ram_on_the_way _roam_on _throw_now _still_hands
# guards: tools/skill_band.gd make
# guards: tools/bot_ram_hand.gd due next on_the_way _nearest

# Rule: a robot with a band rams the light machines on its road to the Warden and throws each at the next one. It leaves
# a machine behind it, behind a wall or a heavy one alone, chases one for 6 s at most, and near the Warden chases none.
# After 12 s without a ram it rests from this for 20 s, and it leaves all machines alone while the park has a task for it.
# Only the newcomer does this. Any other robot goes to the Warden as it always did.

const Game := preload("res://src/game.gd")
const BotRamHand := preload("res://tools/bot_ram_hand.gd")
const World := preload("res://src/world/world.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const SkillBand := preload("res://tools/skill_band.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Flow := preload("res://src/core/flow.gd")
const RunState := preload("res://src/core/run_state.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-60.0, -40.0)
const AHEAD_M := 25.0
# Nearer than a throw needs, and out of the ball's way.
const NEAR_M := 5.0
const STEP_S := 0.1
const LIGHT := "chaser"
const HEAVY := "miniboss"
const LOOK_S := 0.5
# It waits for its reaction time, 0.6 s, before the press. A beat of the music may hold a throw back a little.
const SLOWEST_THROW_S := 1.1


class Yard extends Game:
	func _chosen_table() -> Variant:
		return load("res://src/dev/yard_table.gd")


# Machines of a stage that have a task for the ball.
class Task extends RefCounted:
	var at := Vector3.ZERO

	func strike_target(_from: Vector3) -> Vector3:
		return at


class Pilot extends BotDriver:
	# One step of the robot on its road, and whether it goes for a machine instead of the Warden.
	func rolls(delta: float) -> bool:
		# As tick() does. A boost that falls due is a press too.
		_boost_clock -= delta
		_roam(delta)
		return _goal.begins_with("ram ")

	# As if its last boost were long ago, and a machine so near made it want its special, as one does in a crowd.
	func wants_boost_and_special() -> void:
		_boost_clock = 0.0
		if _cast_phase == "":
			_cast_slot = 2
			_cast_phase = "click"

	# start() would tell it the stage, but it would begin a new run as well.
	func stands_in(stage: int) -> void:
		_stage = stage

	func made_a_hand() -> bool:
		return _ram_hand != null

	func reaction() -> float:
		return _reaction()


# The robot as it was before it had the hand.
class Before extends Pilot:
	func _ram_on_the_way(_at: Node3D, _delta: float) -> bool:
		return false


var _t := T.new("bot_ram_on_the_way_test")
var _game: Yard
var _player: PlayerBall
var _combat: Combat
var _run_state: RunState
var _terrain: Terrain
var _warden: Enemy
var _from := Vector3.ZERO
var _threw := 0
var _blows: Array[Array] = []
var _way := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Yard.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_terrain = _game.ctx.terrain
	var flow: Flow = _game.flow
	flow.force_warden = true
	flow.press_start()
	flow.choose_class(0)
	_run_state = _game.run
	_run_state.set_max_hp(99999.0)
	var events: GameEvents = _game.events
	var _struck := events.enemy_struck.connect(func(who: Node3D, kind: String, _force: float) -> void: _blows.append([who.get_instance_id(), kind]))
	var _told := events.machine_thrown.connect(func(_who: Node3D, _at: Vector3, _going: Vector3, _on_beat: bool) -> void: _threw += 1)
	await _frames(3)
	_warden = flow.warden
	for node in get_nodes_in_group("enemy"):
		if node != _warden:
			node.free()
	_from = _terrain.drop_point(START.x, START.y, 1.05)
	_way = (_warden.global_position - _from).slide(Vector3.UP).normalized()
	for next_m: float in [15.0, 20.0, 25.0]:
		await _rams_and_throws(next_m)
	await _throws_in_time_past_a_near_one()
	await _chases()
	await _who_does_it()
	await _a_task_goes_first()
	await _rests_when_dry()
	await _without_a_band()
	await _gives_up()
	_game.free()
	quit(_t.verdict())


func _rams_and_throws(next_m: float) -> void:
	var pilot := await _robot(_from)
	var first := _machine(LIGHT, _from + _way * AHEAD_M)
	var second := _machine(LIGHT, _from + _way * (AHEAD_M + next_m))
	var first_id := first.get_instance_id()
	# It stands. The first one is free to move, or it could not be thrown.
	second.set_physics_process(false)
	var second_id := second.get_instance_id()
	_blows.clear()
	_threw = 0
	var rang := INF
	var thrown := INF
	var hit := INF
	var near := INF
	for i in 5 * Engine.physics_ticks_per_second:
		var _rams := _step(pilot)
		await physics_frame
		var now := float(i) / Engine.physics_ticks_per_second
		var hand := _combat.machine_throw
		if rang == INF and hand.ringing != null and hand.ringing.id == first_id:
			rang = now
		if thrown == INF and _threw > 0:
			thrown = now
		# A thrown machine hits with a "pin", the ball with a "ram". The pilot's gun has names of its own.
		if [second_id, "pin"] in _blows:
			hit = now
			break
		if not is_instance_valid(second):
			break
		near = _player.ball_position().distance_to(second.global_position)
	var what := "%d m on" % int(next_m)
	var _1 := _t.check("%s: the light machine ahead is rammed" % what, rang < 3.0, "%.2f s" % rang)
	var _2 := _t.check("%s: it is thrown after the reaction time" % what, thrown - rang >= pilot.reaction() - 0.05 and thrown - rang < SLOWEST_THROW_S, "%.2f s after the ram" % (thrown - rang))
	var _3 := _t.check("%s: it hits the second one, which the ball has not reached" % what, hit >= thrown and hit < INF and near > 3.0, "hit %.2f s after the throw, ball %.1f m away" % [hit - thrown, near])
	await _clear()


# The next machine keeps nearer to the ball than a throw needs. A boost and the special are due all
# the while, and each of them is a press that throws.
func _throws_in_time_past_a_near_one() -> void:
	var pilot := await _robot(_from)
	var first := _machine(LIGHT, _from + _way * AHEAD_M)
	var first_id := first.get_instance_id()
	var second: Enemy = null
	_threw = 0
	var rang := INF
	var thrown := INF
	var early: Array[String] = []
	for i in 5 * Engine.physics_ticks_per_second:
		var now := float(i) / Engine.physics_ticks_per_second
		var rings := _combat.machine_throw.ringing != null and _combat.machine_throw.ringing.id == first_id
		if rings and second == null:
			rang = now
			second = _machine(LIGHT, _from)
			second.set_physics_process(false)
		if second != null:
			second.global_position = _player.ball_position() + _way.cross(Vector3.UP) * NEAR_M
			pilot.wants_boost_and_special()
		var _rams := _step(pilot)
		if rings and now - rang < pilot.reaction() - 0.05:
			for press: String in ["fire_pressed", "shift_pressed"]:
				if pilot.source.press.has(press):
					early.append("%s after %.2f s" % [press, now - rang])
			if pilot.source.hold.has("fire_held"):
				early.append("fire held after %.2f s" % (now - rang))
		await physics_frame
		if _threw > 0:
			thrown = now
			break
	var _1 := _t.check("one that walks in: nothing is pressed before the reaction time", second != null and early.is_empty(), ", ".join(early.slice(0, 3)))
	var _2 := _t.check("one that walks in: the throw comes after the reaction time", thrown - rang >= pilot.reaction() - 0.05 and thrown - rang < SLOWEST_THROW_S, "%.2f s after the ram" % (thrown - rang))
	await _clear()


func _who_does_it() -> void:
	for band: String in SkillBand.BANDS:
		_eq_chase("one ahead, as %s" % band, await _goes_for(LIGHT, _from, _way, band), band == "newcomer")
	for policy: String in ["completionist", "random"]:
		_eq_chase("one ahead, with the policy %s" % policy, await _goes_for(LIGHT, _from, _way, "newcomer", policy), false)


func _a_task_goes_first() -> void:
	var world: World = _game.world
	var flow: Flow = _game.flow
	var pilot := await _robot(_from)
	var _there := _machine(LIGHT, _from + _way * AHEAD_M)
	await _frames(2)
	var task := Task.new()
	task.at = _from - _way * AHEAD_M
	# Only the robot sees the task: nothing else of the world looks at it between the two lines.
	var kept: Dictionary = world.contraptions
	world.contraptions = {flow.stage(): task}
	var went := _step(pilot)
	world.contraptions = kept
	_eq_chase("one ahead while the park has a task", went, false)
	_eq_chase("one ahead when the task is done", _step(pilot), true)
	await _clear()


# Three machines that it cannot catch. The ball stands, so only the clock of the hand moves.
func _rests_when_dry() -> void:
	var _seated := await _robot(_from)
	for side: float in [-8.0, 0.0, 8.0]:
		var _there := _machine(LIGHT, _from + _way * AHEAD_M + _way.cross(Vector3.UP) * side)
	await _frames(2)
	var hand := BotRamHand.new(_combat.machine_throw, _player)
	var chased := 0.0
	var rested := 0.0
	var longest := 0.0
	for i in 330:
		var _due := hand.due(STEP_S, 0.6)
		if hand.on_the_way(_warden.global_position, STEP_S) != null:
			chased += STEP_S
			rested = 0.0
		else:
			rested += STEP_S
		longest = maxf(longest, rested)
	var _1 := _t.near("three that it cannot catch: it rests for 20 s", longest, 20.0, 0.5)
	var _2 := _t.check("three that it cannot catch: it chases for 12 s before, and again after", chased > 12.0 and chased < 14.0, "%.1f s of 33" % chased)
	await _clear()


func _chases() -> void:
	var aside := _way.rotated(Vector3.UP, PI * 0.75)
	_eq_chase("one ahead", await _goes_for(LIGHT, _from, _way), true)
	_eq_chase("one behind", await _goes_for(LIGHT, _from, -_way), false)
	_eq_chase("one behind and beside", await _goes_for(LIGHT, _from, aside), false)
	_eq_chase("a %s ahead" % HEAVY, await _goes_for(HEAVY, _from, _way), false)
	var wall := _wall(_from + _way * AHEAD_M * 0.5)
	_eq_chase("one behind a wall", await _goes_for(LIGHT, _from, _way), false)
	wall.free()
	_eq_chase("one 75 m before the Warden", await _goes_for(LIGHT, _before_warden(75.0), _way), true)
	_eq_chase("one 50 m before the Warden", await _goes_for(LIGHT, _before_warden(50.0), _way), false)


func _eq_chase(what: String, got: bool, want: bool) -> void:
	var _4 := _t.eq("goes for %s" % what, got, want)


# Whether it goes for the one machine there is, at any time in the first moment.
func _goes_for(kind: String, from: Vector3, way: Vector3, band := "newcomer", policy := "skipper") -> bool:
	var pilot := await _robot(from, band, policy)
	var there := _machine(kind, from + way * AHEAD_M)
	# A shot left over from the robot before must not wreck it: with no machine there nothing would be tested.
	there.hp = 1e9
	await _frames(2)
	var went := false
	for i in roundi(LOOK_S * Engine.physics_ticks_per_second):
		went = _step(pilot) or went
		await physics_frame
	if not is_instance_valid(there) or there.is_dead():
		var _gone := _t.check("the %s that it may go for is still there" % kind, false)
	await _clear()
	return went


# The ball stands, so it never gets there. Only the clock of the hand moves.
func _gives_up() -> void:
	var _seated := await _robot(_from)
	var _there := _machine(LIGHT, _from + _way * AHEAD_M)
	await _frames(2)
	var hand := BotRamHand.new(_combat.machine_throw, _player)
	var gave_up := INF
	var again := 0
	for i in 150:
		var _due := hand.due(STEP_S, 0.6)
		var rams := hand.on_the_way(_warden.global_position, STEP_S) != null
		if gave_up == INF and not rams:
			gave_up = i * STEP_S
		again += int(gave_up < INF and rams)
	var _5 := _t.near("one that it cannot catch is given up after 6 s", gave_up, 6.0, 0.2)
	var _6 := _t.eq("and is left alone for 9 s then", again, 0)
	await _clear()


# It gives the same orders as a robot that has no such hand.
func _without_a_band() -> void:
	var _there := _machine(LIGHT, _from + _way * AHEAD_M)
	var orders: Array[Dictionary] = []
	for pilot: Pilot in [Pilot.new(_game, "skipper", 1), Before.new(_game, "skipper", 1)]:
		await _seat(pilot, _from)
		_there.global_position = _from + _way * AHEAD_M
		var went := _step(pilot)
		orders.append({"hold": pilot.source.hold.duplicate(), "press": pilot.source.press.duplicate(), "yaw": _game.camera.yaw})
		var _7 := _t.check("without a band it goes to the Warden", not went and not pilot.made_a_hand())
	var _8 := _t.eq("without a band its orders are the old ones", orders[0], orders[1])
	await _clear()


func _wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 8.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.transform = Transform3D(Basis.looking_at(_way), at)
	_game.add_child(wall)
	return wall


func _before_warden(far: float) -> Vector3:
	var at := _warden.global_position - _way * far
	return _terrain.drop_point(at.x, at.z, 1.05)


func _step(pilot: Pilot) -> bool:
	_run_state.hp = _run_state.max_hp
	return pilot.rolls(1.0 / Engine.physics_ticks_per_second)


func _robot(from: Vector3, band := "newcomer", policy := "skipper") -> Pilot:
	var pilot := Pilot.new(_game, policy, 1)
	pilot.band = SkillBand.make(band, 1, 1)
	await _seat(pilot, from)
	return pilot


func _seat(pilot: Pilot, from: Vector3) -> void:
	var flow: Flow = _game.flow
	pilot.stands_in(flow.stage())
	_player.source = pilot.source
	_player.reset_to(from)
	_game.camera.yaw = atan2(-_way.x, -_way.z)
	await _frames(5)


func _machine(kind: String, at: Vector3) -> Enemy:
	return _combat.spawn_enemy(kind, _terrain.drop_point(at.x, at.z, 1.0))


func _clear() -> void:
	for node in get_nodes_in_group("enemy"):
		if node != _warden:
			node.queue_free()
	_combat.machine_throw.clear()
	await _frames(20)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
