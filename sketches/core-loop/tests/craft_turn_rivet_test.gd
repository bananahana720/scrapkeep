extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const T := preload("res://tests/support/t.gd")

# Rivet's first turn, both sides, on a flat floor in the real game.
# - "straight through": a sprint goes through light and heavy machines without losing speed, each one fills
#   the sprint and is a link of the chain, the gun is silent, and a Warden still stops nobody's rebound;
# - "hold the trigger": the sprint lasts as long as the laser hits, and shoves move the ball again.
#   Each machine it goes through is told once, for its look and sound.
# guards: src/movement/player_ball.gd roll_past rolled_past
# guards: src/combat/machine_throw.gd _past_aside
# PLANT --plant-no-turn -> [a shove slides off], [each fills the sprint]: both sides are played without the turn

const RIVET := "runner_gunner"
const THROUGH := "turn_r_through"
const TRIGGER := "turn_r_trigger"
const START := Vector3(0.0, 401.5, 0.0)
const CLOSE := 6
const CLOSE_M := 5.0

var _t := T.new("craft_turn_rivet_test")
var _game
var _player
var _source := Intent.Scripted.new()
var _shots := 0
var _rammed := 0
# How often each machine was run through, by id.
var _told := {}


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
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(RIVET)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(RIVET)
	_game.events.shot_fired.connect(func(_id: String, _from: Vector3, _to: Vector3): _shots += 1)
	_player.ran_through.connect(func(body: Node3D):
		_rammed += 1
		_told[body.get_instance_id()] = int(_told.get(body.get_instance_id(), 0)) + 1)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Rivet is owed a turn in world 2", CraftTurns.due(RIVET, 2), 1)
	await _through()
	await _close()
	await _trigger()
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
	_player.kit.sprinting = false
	_player.chain.reset()
	_player.abilities.refill()
	_shots = 0
	_rammed = 0


func _machine(kind: String, ahead: float) -> Node3D:
	var at := START + Vector3(0.0, 0.0, -ahead)
	var enemy: Node3D = _game.combat.spawn_enemy(kind, at)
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


func _through() -> void:
	await _take(THROUGH)
	var alone := await _slowest_alone()
	await _roll(34.0)
	_source.hold = {"movement_held": true, "move": Vector2(0.0, 1.0)}
	_source.press = {"movement_pressed": true}
	await _wait(0.1)
	_source.hold = {"movement_held": true, "fire_held": true, "move": Vector2(0.0, 1.0)}
	_source.press = {"fire_pressed": true}
	_t.check("the sprint is on", _player.kit.sprinting)
	var kinds := ["chaser", "plated_brute", "chaser", "plated_brute"]
	for i in kinds.size():
		_machine(kinds[i], 24.0 + 20.0 * i)
	var slowest := INF
	var best := 0
	var fullest := 0.0
	for i in 10 * Engine.physics_ticks_per_second:
		if _player.ball_position().z <= START.z - 100.0:
			break
		var left: float = _player.kit.sprint_left
		await physics_frame
		slowest = minf(slowest, _player.planar_velocity().length())
		best = maxi(best, _player.chain.combo)
		fullest = maxf(fullest, _player.kit.sprint_left - left)
	_t.check("four machines take no speed", slowest >= alone - 2.0, "slowest %.1f, on an empty road %.1f" % [slowest, alone])
	_t.check("the ball comes out behind them", _player.ball_position().z <= START.z - 100.0, "%s" % _player.ball_position())
	_t.eq("each is a link of the chain", best, 4)
	_t.check("each fills the sprint", fullest > 0.3, "most given back at once %.2f s" % fullest)
	_t.eq("the gun is silent", _shots, 0)
	_t.eq("each break is told once", _rammed, kinds.size())
	_t.check("a shove slides off", not _player.crowd_control("shove", Vector3.RIGHT))
	var warden := _machine("warden", 200.0)
	_t.check("a Warden is no doorway", not warden.lets_through())


# Machines that stand close together, so that the next is rammed while the last ram still goes on.
func _close() -> void:
	await _take(THROUGH)
	await _roll(34.0)
	_source.hold = {"movement_held": true, "move": Vector2(0.0, 1.0)}
	_source.press = {"movement_pressed": true}
	await _wait(0.1)
	_told.clear()
	for i in CLOSE:
		var _stands := _machine("chaser", 24.0 + CLOSE_M * i)
	# The row is behind the ball by then.
	await _wait(2.2)
	var _once: bool = _t.check("none of a close row is rammed twice in one pass", _told.size() >= 2 and _told.values().max() == 1, str(_told.values()))


# The same run without a machine on it: what the floor and the end of the sprint take by themselves.
func _slowest_alone() -> float:
	await _roll(34.0)
	_source.hold = {"movement_held": true, "move": Vector2(0.0, 1.0)}
	_source.press = {"movement_pressed": true}
	var slowest := INF
	for i in 10 * Engine.physics_ticks_per_second:
		if _player.ball_position().z <= START.z - 100.0:
			break
		await physics_frame
		slowest = minf(slowest, _player.planar_velocity().length())
	_source.hold = {}
	await _wait(0.2)
	_player.kit.sprinting = false
	_player.abilities.refill()
	return slowest


func _trigger() -> void:
	await _take(TRIGGER)
	await _roll(4.0)
	var target := _machine("plated_brute", 30.0)
	_source.hold = {"movement_held": true, "fire_held": true}
	_source.press = {"movement_pressed": true, "fire_pressed": true}
	var lasted := 0.0
	for i in roundi(5.0 * Engine.physics_ticks_per_second):
		var ahead: Vector3 = _game.ctx.aim_forward()
		target.global_position = _player.ball_position() + Vector3(ahead.x, 0.0, ahead.z).normalized() * 9.0
		await physics_frame
		if i > 5 and not _player.kit.sprinting:
			break
		lasted += 1.0 / Engine.physics_ticks_per_second
	_t.check("the gun fires", _shots > 5, "%d shots" % _shots)
	_t.check("and hits", target.hp < target.max_hp, "%.1f taken" % (target.max_hp - target.hp))
	_t.check("the sprint lasts while the laser hits", lasted > 4.8, "%.2f s" % lasted)
	_t.check("a shove moves the ball again", _player.kit.sprinting and _player.crowd_control("shove", Vector3.RIGHT))
	target.queue_free()
	await _wait(2.0)
	_t.check("without hits it runs out", not _player.kit.sprinting)
