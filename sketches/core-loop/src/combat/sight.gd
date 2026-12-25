extends RefCounted

const Weapons := preload("res://src/combat/weapons.gd")

const REACH := {"chaser": 40.0, "lobber": 75.0, "miniboss": 40.0}
const DEFAULT_REACH := 40.0

var player
var combat
var reach := DEFAULT_REACH
# A fight that keeps the player's way free sends the machine to this spot beside it: it takes that for the ball, one that
# stands still. INF: it goes for the ball.
var beside := Vector3.INF
var _enemy: WeakRef


func _init(player_ref, combat_ref, enemy: Node3D, kind: String) -> void:
	player = player_ref
	combat = combat_ref
	reach = REACH.get(kind, DEFAULT_REACH)
	_enemy = weakref(enemy)


func sees() -> bool:
	if combat.cloak_left <= 0.0:
		return true
	var enemy = _enemy.get_ref()
	if not is_instance_valid(enemy):
		return true
	var share: float = combat.cloak_sight() if combat.has_method("cloak_sight") else Weapons.CLOAK_SIGHT
	return enemy.global_position.distance_to(player.ball_position()) <= reach * share


func ball_position() -> Vector3:
	if beside.is_finite():
		return beside
	return player.ball_position() if sees() else combat.cloak_at


# Where the ball is drawn this frame, for a head that follows it.
func shown_position() -> Vector3:
	if beside.is_finite():
		return beside
	return player.shown_position() if sees() else combat.cloak_at


func planar_velocity() -> Vector3:
	return player.planar_velocity() if sees() and not beside.is_finite() else Vector3.ZERO


func add_external_accel(accel: Vector3) -> void:
	player.add_external_accel(accel)


func crowd_control(kind: String, shove := Vector3.ZERO, interrupts := true) -> bool:
	return player.crowd_control(kind, shove, interrupts)
