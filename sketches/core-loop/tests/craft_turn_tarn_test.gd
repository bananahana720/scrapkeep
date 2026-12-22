extends SceneTree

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
# Plant: --plant-no-turn plays both sides without the turn.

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
		await _snap(hz)
		await _leap(hz)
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
