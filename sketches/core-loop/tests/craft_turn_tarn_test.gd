extends SceneTree
# guards: src/combat/combat.gd _clamp_snaps _step_special
# guards: src/combat/tarn_claw.gd can_seize

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Tarn's first turn, both sides, on a flat floor in the real game.
# - "keep hold": a clamped machine stays in the claw until fire throws it, does not slow the ball, hits what
#   it is driven into, leaves faster than the ball, and no sweep goes out meanwhile;
# - "claw to claw": a pull goes to the machine in view, each one reached gives the pull back and is a link
#   of the chain, the ball never gets slower, and without a machine in reach nothing is spent;
#   at 60, 90 and 120 Hz.
# PLANT --plant-no-turn -> [carried along in front], [three leaps, three links at 60 Hz]: both sides are played without the turn

const TARN := "tarn"
const CARRY := "turn_t_carry"
const LEAP := "turn_t_leap"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_tarn_test")
var _game
var _player
var _combat
var _claw
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_claw = _combat.get_node("TarnClaw")
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(TARN)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(TARN)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Tarn is owed a turn in world 2", CraftTurns.due(TARN, 2), 1)
	await _carry()
	await _grab()
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _at_a_wall(hz)
		await _snap(hz)
		await _leap(hz)
		await _leap_up(hz)
		await _ring_holds(hz)
		await _ring_holds_high(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _take(turn: String) -> void:
	_player.tree.restore_turns([] if T.plant_active("--plant-no-turn") else [turn])
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_player.chain.reset()
	_player.abilities.refill()
	_player.abilities.selected = "weapon"


func _machine(kind: String, at: Vector3) -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy(kind, at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _roll(speed: float) -> void:
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await physics_frame
	_player.set_velocity_now(Vector3.FORWARD * speed)
	_player.state.velocity = Vector3.FORWARD * speed


func _carry() -> void:
	await _take(CARRY)
	await _roll(30.0)
	var prey := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -4.0))
	_claw.try_seize([prey])
	var swept: int = _combat.volleys
	_source.hold = {"fire_held": true, "move": Vector2(0.0, 1.0)}
	await _wait(1.5)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_t.check("still in the claw after a second and a half", _claw.carrying())
	var gap := prey.global_position.distance_to(_player.ball_position())
	_t.check("carried along in front", gap < Weapons.CARRY_OFFSET + 1.5, "%.1f m away" % gap)
	_t.check("the ball is not slowed", _player.planar_velocity().length() > 24.0, "%.1f" % _player.planar_velocity().length())
	_t.eq("no sweep while holding", _combat.volleys, swept)
	var other := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -14.0))
	await _wait(0.7)
	_t.check("it hits what it is driven into", other.hp < other.max_hp, "%.1f taken" % (other.max_hp - other.hp))
	_t.check("and is still held", _claw.carrying())
	var own: float = _player.planar_velocity().length()
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _wait(0.05)
	_t.check("fire throws it", not _claw.carrying() and _claw.clamp_hurls.size() == 1)
	_t.check("faster than the ball", float(_claw.last_clamp_hurl.get("speed", 0.0)) <= Weapons.CLAMP_HURL_SPEED and _claw.clamp_hurls.any(
		func(h): return float(h["speed"]) > own + 20.0), "%s" % [_claw.clamp_hurls.map(func(h): return h["speed"])])
	await _wait(1.0)
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _wait(0.6)
	_t.check("then sweeps work again", _combat.volleys > swept)


# Rolled straight at a wall, the carried machine keeps its own place beside the ball, never inside it.
func _at_a_wall(hz: int) -> void:
	await _take(CARRY)
	await _roll(15.0)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 40.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = _player.ball_position() + Vector3(0.0, 10.0, -20.0)
	var prey := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -4.0))
	_claw.try_seize([prey])
	_source.hold = {"fire_held": true, "move": Vector2(0.0, 1.0)}
	var high := 0.0
	for i in roundi(0.8 * hz):
		await physics_frame
		high = maxf(high, prey.global_position.y - _player.ball_position().y)
	_t.check("%d Hz: on open ground it rides level with the ball" % hz, high < 1.0, "%.1f m above" % high)
	var nearest := INF
	for i in roundi(2.2 * hz):
		await physics_frame
		nearest = minf(nearest, prey.global_position.distance_to(_player.ball_position()))
	_source.hold = {}
	_t.check("%d Hz: at a wall it is never inside the ball" % hz, _claw.carrying() and nearest > 2.0, "%.1f m from the ball's middle" % nearest)
	_t.check("%d Hz: nor behind the wall" % hz, prey.global_position.z > wall.global_position.z, "%.1f" % (prey.global_position.z - wall.global_position.z))
	wall.free()


# In play the clamp is strong enough to break a small machine. The one it grabs must live to be carried.
func _grab() -> void:
	await _take(CARRY)
	await _roll(0.0)
	var prey := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -2.8))
	var beside := _machine("chaser", _player.ball_position() + Vector3(3.2, 0.0, 0.0))
	for body in [prey, beside]:
		body.hp = 1.0
	await _wait(0.05)
	_source.press = {"special_pressed": true, "special_held": true}
	_source.hold = {"special_held": true}
	await _wait(0.4)
	_source.hold = {}
	_source.press = {"special_released": true}
	await _wait(0.1)
	_t.check("the clamp does not break what it grabs", _claw.carrying() and is_instance_valid(prey) and is_equal_approx(prey.hp, 1.0))
	_t.check("the others in the clamp are hurt", not is_instance_valid(beside) or beside.is_dead())


# With the button held the clamp closes on the first machine the ball comes to, at full roll.
func _snap(hz: int) -> void:
	await _take(CARRY)
	await _roll(28.0)
	var prey := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -20.0))
	_source.press = {"special_pressed": true, "special_held": true}
	_source.hold = {"special_held": true}
	await _wait(0.2)
	_t.check("nothing in reach, the clamp stays open at %d Hz" % hz, not _claw.carrying())
	await _wait(0.8)
	_source.hold = {}
	_t.check("it closes on the first one it meets at %d Hz" % hz, _claw.holds(prey))
	_t.check("and the ball rolls on at %d Hz" % hz, _player.planar_velocity().length() > 20.0, "%.1f" % _player.planar_velocity().length())


func _leap(hz: int) -> void:
	await _take(LEAP)
	await _roll(30.0)
	await _wait(0.1)
	_source.press = {"movement_pressed": true, "shift_pressed": true}
	await _wait(0.1)
	_t.check("no machine, nothing spent at %d Hz" % hz, _player.abilities.ready(AbilityState.MOVEMENT))
	var at: Vector3 = _player.ball_position()
	var row: Array = []
	for i in 3:
		row.append(_machine("chaser", at + Vector3([2.5, -2.5, 2.5][i], 0.0, -18.0 * (i + 1))))
	var links := 0
	var slowest := INF
	for i in 3:
		await _wait(0.06)
		_source.press = {"shift_pressed": true}
		await _wait(0.05)
		for k in roundi(1.3 * hz):
			await physics_frame
			slowest = minf(slowest, _player.planar_velocity().length())
			if _player.abilities.ready(AbilityState.MOVEMENT):
				break
		links = maxi(links, _player.chain.combo)
	for k in 3:
		await physics_frame
	_t.eq("three leaps, three links at %d Hz" % hz, links, 3)
	_t.check("never slower at %d Hz" % hz, slowest > 24.0, "slowest %.1f" % slowest)
	_t.check("each reached machine gives the claw back at %d Hz" % hz, _player.abilities.ready(AbilityState.MOVEMENT))
	_t.check("off the last one into the air at %d Hz" % hz, _player.state.velocity.y > 3.0, "%s" % _player.state.velocity)


# A machine above or below the ball costs height, not speed.
func _leap_up(hz: int) -> void:
	for lift in [-6.0, 6.0]:
		await _take(LEAP)
		_player.reset_to(START + Vector3.UP * 10.0)
		_game.camera.snap(Vector3.FORWARD, 0.0)
		await physics_frame
		_player.set_velocity_now(Vector3.FORWARD * 30.0)
		_player.state.velocity = Vector3.FORWARD * 30.0
		var target := _machine("chaser", _player.ball_position() + Vector3(0.0, lift, -20.0))
		target.set_physics_process(false)
		await _wait(0.05)
		_source.press = {"movement_pressed": true, "shift_pressed": true}
		var slowest := INF
		var nearest := INF
		for i in roundi(0.6 * hz):
			await physics_frame
			slowest = minf(slowest, _player.planar_velocity().length())
			nearest = minf(nearest, _player.ball_position().distance_to(target.global_position))
		_t.check("a machine %+.0f m off is reached at %d Hz" % [lift, hz], nearest < 3.5, "%.1f m" % nearest)
		_t.check("and costs no speed at %d Hz" % hz, slowest > 28.0, "slowest %.1f" % slowest)


# At the edge of the claw's reach the ring stays on the machine it is on.
func _ring_holds(hz: int) -> void:
	await _take(LEAP)
	await _roll(0.0)
	var target := _machine("chaser", _player.ball_position() + Vector3(0.0, 0.0, -Augments.LEAP_REACH - 1.5))
	target.set_physics_process(false)
	await _wait(0.1)
	_t.check("past the reach nothing is marked at %d Hz" % hz, _player.leap_offered() == null)
	target.global_position.z = _player.ball_position().z - Augments.LEAP_REACH + 1.5
	await _wait(0.1)
	_t.eq("in reach it is at %d Hz" % hz, _player.leap_offered(), target)
	var lost := 0
	for i in 12:
		target.global_position.z = _player.ball_position().z - Augments.LEAP_REACH + (1.0 if i % 2 == 0 else -1.0)
		await physics_frame
		await physics_frame
		lost += int(_player.leap_offered() != target)
	_t.eq("across the edge and back it stays at %d Hz" % hz, lost, 0)
	target.global_position.z = _player.ball_position().z - Augments.LEAP_KEEP_REACH - 1.5
	await _wait(0.1)
	_t.check("well past it is let go at %d Hz" % hz, _player.leap_offered() == null)


# The same at the steepest climb a leap makes. Each look starts from the same speed and place.
func _ring_holds_high(hz: int) -> void:
	await _take(LEAP)
	var gravity: float = _game.tuning.f("gravity")
	var limit := 0.0
	while absf(Augments.leap_velocity(Vector3(0.0, limit, -12.0), Vector3.ZERO, gravity).y) <= Augments.LEAP_RISE:
		limit += 0.05
	_player.reset_to(START)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await _wait(0.1)
	var target := _machine("chaser", _player.ball_position() + Vector3(0.0, limit + 1.0, -12.0))
	target.set_physics_process(false)
	await _wait(0.1)
	_t.check("too steep a climb is not marked at %d Hz" % hz, _player.leap_offered() == null)
	target.global_position.y = _player.ball_position().y + limit - 0.4
	await _wait(0.1)
	_t.eq("one it can make is at %d Hz" % hz, _player.leap_offered(), target)
	var lost := 0
	for i in 12:
		target.global_position.y = _player.ball_position().y + limit + (-0.4 if i % 2 == 0 else 0.4)
		await physics_frame
		await physics_frame
		lost += int(_player.leap_offered() != target)
	_t.eq("across that limit and back the ring stays at %d Hz" % hz, lost, 0)
	target.global_position.y = _player.ball_position().y + limit * 1.4
	await _wait(0.1)
	_t.check("well past it is let go at %d Hz too" % hz, _player.leap_offered() == null)
