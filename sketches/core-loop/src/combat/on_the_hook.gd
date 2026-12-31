extends RefCounted

# A machine on the hook does nothing but be on the hook. It starts no attack
# (AttackBudget refuses it) and stands where it is, what it had begun breaks off
# in the frame the hook bites, and its friends' shots land on it.
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Augments := preload("res://src/movement/augments.gd")


static func holds(unit: Node) -> bool:
	return unit != null and is_instance_valid(unit) and PackPressure.is_harpooned_by(unit, _player(unit.get("target")))


# The machine this ball's hook is in, or null.
static func caught(target) -> Node3D:
	var player = _player(target)
	var kit = player.get("kit") if player != null else null
	var body = kit.get("anchor_body") if kit != null else null
	if not is_instance_valid(body) or not body.is_in_group("enemy") or not PackPressure.is_harpooned_by(body, player):
		return null
	return body as Node3D


static func bite(body: Node3D, _at: Vector3) -> void:
	if body != null and body.has_method("drop_everything"):
		body.drop_everything()


# The machine gives the hook nothing to hold any more. The ball rolls on as it was.
static func let_off(unit: Node) -> void:
	if holds(unit):
		_player(unit.get("target")).cut_line("passed")


# Where a hook that was thrown and found no hold meets this machine; Vector3.INF when it flies past or never gets there.
static func bounces_off(unit: PhysicsBody3D) -> Vector3:
	var player = _player(unit.get("target"))
	if player == null:
		return Vector3.INF
	var ball: Vector3 = player.ball_position()
	var hit := unit.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ball,
		ball + player.kit.empty_way * (float(player.kit.empty_reach) + 0.5), Augments.WORLD_MASK | Augments.ENEMY_MASK))
	return hit.position if hit.get("collider") == unit else Vector3.INF


# How near a flying shot has to pass to land on the machine instead of going by.
static func in_the_way(body: Node3D, from: Vector3, to: Vector3, shot_radius: float) -> bool:
	var near := Geometry3D.get_closest_point_to_segment(body.global_position, from, to)
	return near.distance_to(body.global_position) <= maxf(float(body.get("radius")), float(body.get("half_height"))) + shot_radius


static func _player(target) -> Variant:
	if target == null or not is_instance_valid(target):
		return null
	return target.player if "player" in target else target
