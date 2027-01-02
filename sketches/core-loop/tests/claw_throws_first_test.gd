extends SceneTree
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")
# guards: src/combat/machine_throw.gd step
# guards: src/combat/combat.gd _wire_throw

# Tarn is picked in the menu and the clamp closes by its own button. With "keep hold" the ball rams another machine with
# the one it holds, and the next press of fire throws the held one, not the one that was hit. After that the press is
# for what the ball rams again.

const Game := preload("res://src/game.gd")
const Flow := preload("res://src/core/flow.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Combat := preload("res://src/combat/combat.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const TarnClaw := preload("res://src/combat/tarn_claw.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const CARRY := "turn_t_carry"
const START := Vector3(0.0, 401.5, 0.0)
const MPS := 28.0

var _t := T.new("claw_throws_first_test")
var _game: Game
var _claw: TarnClaw
var _source := Intent.Scripted.new()
var _threw: Array[Node3D] = []
var _rammed: Array[Node3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	var flow: Flow = _game.flow
	flow.press_start()
	for i: int in flow.classes.size():
		if (flow.classes[i] as ClassDef).id == "tarn":
			flow.choose_class(i)
	_t.eq("Tarn is picked in the menu", (_game.run.class_def as ClassDef).id, "tarn")
	_claw = (_game.combat as Combat).get_node("TarnClaw") as TarnClaw
	_game.events.machine_thrown.connect(_on_thrown)
	_game.events.enemy_struck.connect(_on_struck)
	_deck()
	await _wait(0.4)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _ram_and_throw(hz)
		await _takes_the_next_throw(hz)
		await _dies_in_the_claw(hz)
	_game.free()
	quit(_t.verdict())


func _on_thrown(enemy: Node3D, _from: Vector3, _way: Vector3, _on_beat: bool) -> void:
	_threw.append(enemy)


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if kind == "ram":
		_rammed.append(enemy)


# A flat floor high above the park.
func _deck() -> void:
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _ahead(metres: float) -> EnemyBase:
	var at: Vector3 = _game.player.ball_position() + Vector3.FORWARD * metres
	var enemy: EnemyBase = (_game.combat as Combat).spawn_enemy("chaser", at) as EnemyBase
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.max_hp = 100000.0
	enemy.hp = 100000.0
	return enemy


func _rolls() -> void:
	_source.hold = {}
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_game.player.tree.restore_turns([CARRY])
	_game.player.abilities.refill()
	_game.player.reset_to(START, Vector3.FORWARD * MPS)
	_game.camera.snap(Vector3.FORWARD, 0.0)
	await _wait(0.1)


func _ram_and_throw(hz: int) -> void:
	await _rolls()
	var held := _ahead(20.0)
	_source.press = {"special_pressed": true, "special_held": true}
	_source.hold = {"special_held": true, "move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_t.check("%d Hz, the clamp closes on the first machine it meets" % hz, _claw.holds(held))
	var other := _ahead(14.0)
	# The held one touches it first. Only when the ball itself rams it, it is one for the main throw.
	_rammed.clear()
	for i in 2 * hz:
		await physics_frame
		if other in _rammed:
			break
	var hit := other in _rammed
	await _wait(0.1)
	_threw.clear()
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _wait(0.05)
	_t.check("%d Hz, after it rammed another one the press throws the held one" % hz, hit and not _claw.carrying() and _claw.clamp_hurls.size() == 1, "rammed %s, still held %s" % [hit, _claw.carrying()])
	_t.check("%d Hz, and not the one that was rammed" % hz, _threw.is_empty(), str(_threw))
	await _wait(1.5)
	var next := _ahead(14.0)
	for i in 2 * hz:
		await physics_frame
		if next.hp < next.max_hp:
			break
	await _wait(0.1)
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _wait(0.05)
	_t.check("%d Hz, with an empty claw the press throws what the ball rams" % hz, _threw == [next], str(_threw))


# The ball rams a machine, which then rides before it until the next throw. The clamp closes on that very one: it stays
# before the ball, and the press throws it from the claw.
func _takes_the_next_throw(hz: int) -> void:
	await _rolls()
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var ridden := _ahead(14.0)
	var rides := false
	for i in hz:
		await physics_frame
		var ring: RefCounted = (_game.combat as Combat).machine_throw.ringing
		rides = ring != null and ring.get("enemy") == ridden and ring.get("held")
		if rides:
			break
	_source.press = {"special_pressed": true, "special_held": true}
	_source.hold = {"special_held": true, "move": Vector2(0.0, 1.0)}
	await _wait(0.4)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	var rolled: float = _game.player.planar_velocity().length()
	_rammed.clear()
	var farthest := 0.0
	for i in int(0.5 * hz):
		await physics_frame
		farthest = maxf(farthest, ridden.global_position.distance_to(_game.player.ball_position()))
	_t.check("%d Hz, the clamp takes the one that waits for the next throw" % hz, rides and _claw.holds(ridden), "rode %s, held %s" % [rides, _claw.holds(ridden)])
	_t.check("%d Hz, and the ball still passes through it, should a wall push it back" % hz, _game.player.exceptions.holding(ridden), "")
	_t.check("%d Hz, and keeps it before the ball, which does not run into it" % hz, farthest < 5.5 and ridden not in _rammed and _game.player.planar_velocity().length() > rolled - 3.0,
		"%.1f m away at most, rammed %s, %.1f to %.1f m/s" % [farthest, ridden in _rammed, rolled, _game.player.planar_velocity().length()])
	_threw.clear()
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _wait(0.05)
	_t.check("%d Hz, and the press throws it from the claw" % hz, _claw.clamp_hurls.size() == 1 and _claw.clamp_hurls[0]["enemy"] == ridden and _threw.is_empty(), str(_threw))


# A horde makes the body of a dead machine ready again in the same step. The claw must not keep it, nor may it stay one that
# the ball passes through.
func _dies_in_the_claw(hz: int) -> void:
	await _rolls()
	for i in 26:
		_ahead(-60.0 - 2.0 * i)
	var held := _ahead(20.0)
	_source.press = {"special_pressed": true, "special_held": true}
	_source.hold = {"special_held": true, "move": Vector2(0.0, 1.0)}
	await _wait(1.0)
	var was: bool = _claw.holds(held) and _game.player.exceptions.holding(held)
	held.take_damage(1000000.0)
	await _wait(0.1)
	_t.check("%d Hz, a machine that dies in the clamp is used again by the horde" % hz, was and is_instance_valid(held), "held before: %s" % was)
	_t.check("%d Hz, and neither the clamp keeps it nor does the ball pass through it" % hz,
		is_instance_valid(held) and not _claw.holds(held) and not _game.player.exceptions.holding(held), "")
