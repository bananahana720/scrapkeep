# smoke: fixed-fps=90 timeout=180s
extends SceneTree
# guards: tools/bot_driver.gd _ram_on_the_way _roam_on
# guards: tools/bot_ram_hand.gd due next on_the_way _nearest

# Rule: a robot with a band rams the light machines on its road to the Warden and throws each at the next one. It leaves
# a machine behind it, behind a wall or a heavy one alone, chases one for 6 s at most, and near the Warden chases none.
# A robot without a band goes to the Warden as it always did.

const Game := preload("res://src/game.gd")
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
const LIGHT := "chaser"
const HEAVY := "miniboss"
const LOOK_S := 0.5
# It waits for its reaction time, 0.6 s, before the press. A beat of the music may hold a throw back a little.
const SLOWEST_THROW_S := 0.9


class Yard extends Game:
	func _chosen_table() -> Variant:
		return load("res://src/dev/yard_table.gd")


class Pilot extends BotDriver:
	# One step of the robot on its road, and whether it goes for a machine instead of the Warden.
	func rolls(delta: float) -> bool:
		_roam(delta)
		return _goal.begins_with("ram ")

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
	await _chases()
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
	var _3 := _t.check("%s: it hits the second one, which the ball has not reached" % what, hit >= thrown and hit < INF and near > 4.0, "hit %.2f s after the throw, ball %.1f m away" % [hit - thrown, near])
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
func _goes_for(kind: String, from: Vector3, way: Vector3) -> bool:
	var pilot := await _robot(from)
	var _there := _machine(kind, from + way * AHEAD_M)
	await _frames(2)
	var went := false
	for i in roundi(LOOK_S * Engine.physics_ticks_per_second):
		went = _step(pilot) or went
		await physics_frame
	await _clear()
	return went


# The ball is held where it is, so it never gets there.
func _gives_up() -> void:
	var pilot := await _robot(_from)
	var _there := _machine(LIGHT, _from + _way * AHEAD_M * 2.0)
	await _frames(2)
	var gave_up := INF
	var again := 0
	for i in roundi(7.5 * Engine.physics_ticks_per_second):
		_player.reset_to(_from)
		_there.global_position = _from + _way * AHEAD_M * 2.0
		var rams := _step(pilot)
		if gave_up == INF and not rams:
			gave_up = float(i) / Engine.physics_ticks_per_second
		again += int(gave_up < INF and rams)
		await physics_frame
	var _5 := _t.near("one that it cannot catch is given up after 6 s", gave_up, 6.0, 0.1)
	var _6 := _t.eq("and is left alone then", again, 0)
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


func _robot(from: Vector3) -> Pilot:
	var pilot := Pilot.new(_game, "skipper", 1)
	pilot.band = SkillBand.make("newcomer", 1, 1)
	await _seat(pilot, from)
	return pilot


func _seat(pilot: Pilot, from: Vector3) -> void:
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
	await _frames(20)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
