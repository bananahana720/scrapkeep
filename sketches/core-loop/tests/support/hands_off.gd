extends RefCounted

# A ball nobody steers with a mixed pack round it, in the real game on the Dam,
# with its Warden awake or in the open park. The pack never dies, nor does the ball.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PACK := ["chaser", "chaser", "chaser", "chaser", "ramp_flipper", "boom_tender", "plated_brute", "mag_trapper", "lobber"]
const FROM_WARDEN_M := 24.0
const ARRIVE_M := 11.0
const LIFE := 1.0e6

var game
var pack: Array = []
# Keeps the ball where it began: hits would otherwise knock it across the park
# and leave the slow machines behind.
var held := false
var _tree: SceneTree
var _start := Vector3.ZERO


func boot(tree: SceneTree) -> void:
	_tree = tree
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	tree.root.add_child(game)
	while game.flow == null:
		await tree.physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)


func begin(hz: int, warden_awake: bool, kinds: Array = PACK) -> void:
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 8
	game.ctx.calm = true
	game.flow.force_warden = warden_awake
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _tree.physics_frame
	await _tree.physics_frame
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	game.world.process_mode = Node.PROCESS_MODE_DISABLED
	for enemy in _tree.get_nodes_in_group("enemy"):
		if enemy != game.flow.warden:
			enemy.queue_free()
	await _tree.physics_frame
	AttackBudget.reset_tree(_tree)
	var beacon: Vector3 = game.ctx.terrain.beacon_point(1)
	var start: Vector3 = game.ctx.terrain.spawn_point(1)
	var way := Vector3(start.x - beacon.x, 0.0, start.z - beacon.z).normalized()
	var at: Vector3 = _on_ground(beacon + way * FROM_WARDEN_M, Tuning.RADIUS)
	_start = at
	game.player.reset_to(at)
	game.run.set_max_hp(LIFE)
	pack.clear()
	for i in kinds.size():
		var yaw := TAU * float(i) / kinds.size()
		pack.append(game.combat.spawn_enemy(kinds[i], _on_ground(at + Vector3(sin(yaw), 0.0, cos(yaw)) * ARRIVE_M, 1.6),
			"", Vector3.INF, 1.0e4))
	if warden_awake:
		game.events.enemy_struck.emit(game.flow.warden, "ram", 1.0)
	game.ctx.calm = false


# The ball and the ring of its pack somewhere else, for a fight that needs a certain spot. A held ball stays there.
func move_to(at: Vector3, ring := ARRIVE_M) -> void:
	_start = _on_ground(at, Tuning.RADIUS)
	game.player.reset_to(_start)
	for i in pack.size():
		var yaw := TAU * float(i) / pack.size()
		put_at(pack[i], at + Vector3(sin(yaw), 0.0, cos(yaw)) * ring)


func put_at(enemy: Node3D, at: Vector3) -> void:
	enemy.global_position = _on_ground(at, 1.6)


# Where a held ball stands from now on. The pack stays where it is.
func hold_at(at: Vector3) -> void:
	_start = _on_ground(at, Tuning.RADIUS)


func tick() -> void:
	game.run.hp = game.run.max_hp
	if held:
		game.player.reset_to(_start)
	await _tree.physics_frame


# Read off the machines themselves and not off the book that lets them in.
func attacking(enemy: Node3D) -> bool:
	return enemy.telegraph() != null or enemy.is_in_group(AttackBudget.ATTACKING) or float(enemy.get("charge") if "charge" in enemy else 0.0) > 0.0


func attackers() -> Dictionary:
	var out := {}
	for enemy in pack:
		if is_instance_valid(enemy) and not enemy.is_dead() and attacking(enemy):
			out[enemy.get_instance_id()] = enemy.kind
	for shot in _tree.get_nodes_in_group("enemy_shot"):
		if shot.get("lobber") != null and is_instance_valid(shot.lobber) and not shot.returned:
			out[shot.lobber.get_instance_id()] = shot.lobber.kind
	return out


# What makes a machine count as attacking, for a failing check.
func why(id: int) -> String:
	var enemy = instance_from_id(id)
	if not is_instance_valid(enemy):
		return "gone"
	var said := PackedStringArray()
	if enemy.is_in_group(AttackBudget.ATTACKING):
		said.append("turn")
	if enemy.telegraph() != null:
		said.append("mark")
	if "charge" in enemy and float(enemy.charge) > 0.0:
		said.append("charge")
	for shot in _tree.get_nodes_in_group("enemy_shot"):
		if shot.get("lobber") == enemy:
			said.append("shell")
	return "%s(%s)" % [enemy.kind, " ".join(said)]


# Free to walk off: it can walk, is not attacking and not getting over an attack or a knock.
func free_to_go(enemy: Node3D) -> bool:
	if attacking(enemy) or enemy.kind == "lobber" or enemy.is_knocked():
		return false
	if "stun_left" in enemy and enemy.stun_left > 0.0 or "recover_left" in enemy and enemy.recover_left > 0.0:
		return false
	return not enemy.has_method("state_name") or enemy.state_name() != "recover"


# Stands a machine `metres` from the ball, on the side it is on now.
func put_off(enemy: Node3D, metres: float) -> void:
	var ball: Vector3 = game.player.ball_position()
	var out := Vector3(enemy.global_position.x - ball.x, 0.0, enemy.global_position.z - ball.z).normalized()
	enemy.global_position = _on_ground(ball + out * metres, 1.6)


func metres_off(enemy: Node3D) -> float:
	var ball: Vector3 = game.player.ball_position()
	return Vector2(enemy.global_position.x - ball.x, enemy.global_position.z - ball.z).length()


func _on_ground(at: Vector3, lift: float) -> Vector3:
	return Vector3(at.x, game.ctx.terrain.height(at.x, at.z) + lift, at.z)
