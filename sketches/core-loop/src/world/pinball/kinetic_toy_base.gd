class_name KineticToyBase
extends Node3D

## Narrow public interface shared by all kinetic pinball playfield interactables.
## Lives in layer `world` (may only import core/movement/build/combat/world).
## Emits domain signals so presentation/dev controllers can bind SFX/VFX/scoring
## without upward imports or cross-module private reach-ins.

const KineticToyConfigScript := preload("res://src/world/pinball/kinetic_toy_config.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")

signal toy_triggered(toy: KineticToyBase, cause: String, at: Vector3)
signal enemy_launched(toy: KineticToyBase, enemy: Node3D, impulse: Vector3, damage: float, chain_stacks: int)
signal player_launched(toy: KineticToyBase, impulse: Vector3, cause: String)
signal bolt_ricocheted(toy: KineticToyBase, at: Vector3, normal: Vector3)
signal shell_deflected(toy: KineticToyBase, shell: Node3D, at: Vector3)

@export var config: KineticToyConfig
@export var escape_hint: Vector3 = Vector3.ZERO

# Faster than any machine walks.
const THROWN_MPS := 9.0
const THROW_WORTH_MOST := 3.0
const NUDGE_MPS := 7.0

var toy_kind: String = "toy"
var trigger_count: int = 0

var _clock_s: float = 0.0
var _global_cd: float = 0.0
var _overcharge_left: float = 0.0
var _chain_state: Dictionary = {}
var _corner_history: Array = []
var _owned_colliders: Array[CollisionObject3D] = []
var _built: bool = false


static func drop(_result: Variant) -> void:
	pass


static func is_dead_actor(actor: Object) -> bool:
	return actor.has_method("is_dead") and bool(actor.call("is_dead"))


func _say_triggered(cause: String, at: Vector3) -> void:
	toy_triggered.emit(self, cause, at)


func _say_enemy_launched(enemy: Node3D, impulse: Vector3, damage: float, chain_stacks: int) -> void:
	enemy_launched.emit(self, enemy, impulse, damage, chain_stacks)


func _say_player_launched(impulse: Vector3, cause: String) -> void:
	player_launched.emit(self, impulse, cause)


func _say_ricocheted(at: Vector3, normal: Vector3) -> void:
	bolt_ricocheted.emit(self, at, normal)


func _say_shell_deflected(shell: Node3D, at: Vector3) -> void:
	shell_deflected.emit(self, shell, at)


func setup_toy(cfg: KineticToyConfig = null, shared_chain_state := {}, shared_corner_history := []) -> void:
	if cfg != null:
		config = cfg
	elif config == null:
		config = _make_default_config()
	_chain_state = shared_chain_state
	_corner_history = shared_corner_history
	_rebuild_geometry()
	reset_toy()


func _make_default_config() -> KineticToyConfig:
	return KineticToyConfigScript.new()


func _rebuild_geometry() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_owned_colliders.clear()
	_build_toy_geometry()
	_built = true


func _build_toy_geometry() -> void:
	pass


func _register_collider(body: CollisionObject3D, face_tag := "") -> void:
	if body == null:
		return
	body.set_meta("pinball_toy", self)
	if face_tag != "":
		body.set_meta("pinball_face", face_tag)
	if not _owned_colliders.has(body):
		_owned_colliders.append(body)


func register_colliders(registry: Dictionary) -> void:
	for body in _owned_colliders:
		if is_instance_valid(body):
			registry[body.get_instance_id()] = self


func owned_colliders() -> Array[CollisionObject3D]:
	return _owned_colliders.duplicate()


func receive_conduit_charge(cooldown_shave: float, overcharge_add: float, max_overcharge := 5.0) -> void:
	_global_cd = maxf(0.0, _global_cd - cooldown_shave)
	_overcharge_left = minf(max_overcharge, _overcharge_left + overcharge_add)


func step_toy(delta: float, player: Node3D, enemies: Array) -> void:
	if not _built:
		setup_toy(config, _chain_state, _corner_history)
	_clock_s += delta
	_global_cd = maxf(0.0, _global_cd - delta)
	_overcharge_left = maxf(0.0, _overcharge_left - delta)
	_step_toy_physics(delta, player, _sorted_live_enemies(enemies))
	_step_toy_visuals(delta)


func _step_toy_physics(_delta: float, _player: Node3D, _enemies: Array) -> void:
	pass


func _step_toy_visuals(_delta: float) -> void:
	pass


func sync_live_enemies(_enemies: Array) -> void:
	pass


func on_shot_hit(_bolt: Dictionary, _collider: Object, _hit_pos: Vector3, _hit_normal: Vector3) -> bool:
	return false


func on_bolt_post_bounce(_bolt: Dictionary, _at: Vector3, _enemies: Array) -> void:
	pass


func on_bolt_flight(_bolt: Dictionary, _from: Vector3, _to: Vector3) -> bool:
	return false


func query_state() -> Dictionary:
	return {
		"id": String(config.toy_id) if config != null else String(name),
		"kind": toy_kind,
		"cooldown_left": _global_cd,
		"overcharge_left": _overcharge_left,
		"triggers": trigger_count,
		"ready": _global_cd <= 0.0,
	}


func reset_toy() -> void:
	_clock_s = 0.0
	_global_cd = 0.0
	_overcharge_left = 0.0
	trigger_count = 0
	_reset_toy_state()


func _reset_toy_state() -> void:
	pass


static func _sorted_live_enemies(enemies: Array) -> Array:
	var live: Array = []
	for enemy: Variant in enemies:
		if not is_instance_valid(enemy) or not (enemy is Node3D):
			continue
		if is_dead_actor(enemy):
			continue
		live.append(enemy)
	live.sort_custom(func(a: Node3D, b: Node3D) -> bool: return SpatialHash.target_before(a, b))
	return live


static func _player_position(player: Node3D) -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.INF
	if player.has_method("ball_position"):
		return player.call("ball_position")
	if player.has_method("shown_position"):
		return player.call("shown_position")
	return Vector3.INF


static func _player_velocity(player: Node3D) -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var st: Variant = player.get("state")
	if st is Dictionary:
		var row: Dictionary = st
		if row.get("velocity") is Vector3:
			return row["velocity"]
	elif st is Object:
		var body: Object = st
		if body.get("velocity") is Vector3:
			return body.get("velocity")
	if player.get("linear_velocity") is Vector3:
		return player.get("linear_velocity")
	return Vector3.ZERO


static func _player_active(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if player.has_method("is_frozen") and bool(player.call("is_frozen")):
		return false
	return true


# What the player throws at a toy gets hurt; what only walks into one is nudged off, slower than a throw, or the bowl would play itself.
# Ask before the toy launches it, while it still has the speed it came with.
static func _was_thrown(enemy: Node3D) -> bool:
	# Its own lunge is fast too, so only the speed of a knock counts.
	return enemy.has_method("knocked_speed") and float(enemy.call("knocked_speed")) >= THROWN_MPS


# The harder it was thrown in, the more the toy hurts it, so a fast aimed ram beats a push.
# Ask before the launch, like _was_thrown.
static func _throw_worth(enemy: Node3D) -> float:
	if not enemy.has_method("knocked_speed"):
		return 1.0
	return clampf(float(enemy.call("knocked_speed")) / THROWN_MPS, 1.0, THROW_WORTH_MOST)


static func _nudge_off(enemy: Node3D, away: Vector3) -> void:
	if enemy.has_method("redirect_knock"):
		enemy.call("redirect_knock", away, NUDGE_MPS, 2.0)


static func _apply_enemy_damage(enemy: Node3D, damage: float, source_tag: String) -> float:
	if damage <= 0.0 or not is_instance_valid(enemy):
		return 0.0
	if enemy.has_method("is_dead") and bool(enemy.call("is_dead")):
		return 0.0
	if "last_damage_source" in enemy:
		enemy.set("last_damage_source", source_tag)
	if enemy.has_method("take_damage"):
		return float(enemy.call("take_damage", damage))
	return 0.0


static func _active_mortar_shells(tree: SceneTree) -> Array:
	if tree == null or tree.get_node_count_in_group("enemy_shot") == 0:
		return []
	var shells: Array = []
	for shell in tree.get_nodes_in_group("enemy_shot"):
		if is_instance_valid(shell) and shell is Node3D and not bool(shell.get("returned")):
			shells.append(shell)
	shells.sort_custom(func(a: Node3D, b: Node3D) -> bool: return SpatialHash.target_before(a, b))
	return shells
