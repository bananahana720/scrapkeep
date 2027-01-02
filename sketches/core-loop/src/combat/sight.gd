extends RefCounted

const Weapons := preload("res://src/combat/weapons.gd")
const WayOut := preload("res://src/combat/way_out.gd")

const REACH := {"chaser": 40.0, "lobber": 75.0, "miniboss": 40.0}
const DEFAULT_REACH := 40.0

var player
var combat
var reach := DEFAULT_REACH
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
	return player.ball_position() if sees() else combat.cloak_at


# Where the ball is drawn this frame, for a head that follows it.
func shown_position() -> Vector3:
	return player.shown_position() if sees() else combat.cloak_at


func planar_velocity() -> Vector3:
	return player.planar_velocity() if sees() else Vector3.ZERO


# Whether the ball can roll on level enough ground from one place to another. A ray or two for each metre.
func can_roll(from: Vector3, to: Vector3) -> bool:
	@warning_ignore("unsafe_method_access")
	return WayOut.can_roll(from, to, player.active_body())


# How many metres of ground more than the ball needs to stop on lie behind the edge of `mark`, if it leaves that way. INF
# where no drop is in reach. Reckoned as the arrow over the ball reckons it.
func room_past(mark: Dictionary, out: Vector3) -> float:
	@warning_ignore("unsafe_method_access", "unsafe_property_access")
	return combat.near_miss.room_past(mark, ball_position(), planar_velocity(), out)


func add_external_accel(accel: Vector3) -> void:
	player.add_external_accel(accel)


func crowd_control(kind: String, shove := Vector3.ZERO, interrupts := true) -> bool:
	return player.crowd_control(kind, shove, interrupts)
