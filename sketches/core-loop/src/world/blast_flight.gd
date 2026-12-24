extends RefCounted
## The machines on a rock face and in front of it run when its siren howls. Each looks up after a moment of
## its own and then takes the nearest way out. One in the middle of a blow or a throw finishes that first.

const DamageDoor := preload("res://src/combat/damage_door.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")

## How fast a machine runs, and how far past the edge of the danger it goes.
const RUN_MPS := 15.0
const CLEAR_M := 9.0
const LOOK_UP_S := Vector2(0.4, 2.2)
const TELL_AGAIN_S := 0.5

var _told_at := {}
var _order := {}


## `place` and `size` are the block's (x across, y above its top, z forward), `run_m` how far the rock runs
## on in front of it. `t` counts from the start of the siren. Returns how many were sent running now.
func step(tree: SceneTree, place: Transform3D, size: Vector3, run_m: float, t: float) -> int:
	var sent := 0
	for enemy in tree.get_nodes_in_group("enemy"):
		if DamageDoor.dead(enemy) or SiltBoil.set_piece(enemy) or not enemy.has_method("rally_to"):
			continue
		var id: int = enemy.get_instance_id()
		if not _order.has(id):
			_order[id] = _order.size()
		if t < lerpf(LOOK_UP_S.x, LOOK_UP_S.y, fposmod(_order[id] * 0.618034, 1.0)) or t < float(_told_at.get(id, -INF)) + TELL_AGAIN_S:
			continue
		var at: Vector3 = place.affine_inverse() * enemy.global_position
		var way := way_out(at, size, run_m)
		if way == Vector3.ZERO:
			continue
		_told_at[id] = t
		if enemy.rally_to(place * (at + way), maxf(TELL_AGAIN_S, way.length() / RUN_MPS)):
			sent += 1
	return sent


func reset() -> void:
	_told_at.clear()
	_order.clear()


## The shortest way out of the danger from `at`, zero when it is not in it.
static func way_out(at: Vector3, size: Vector3, run_m: float) -> Vector3:
	var half := size.z * 0.5
	var on_top := at.y > -size.y * 0.5 and at.z < size.x + 2.0
	var front := size.x + run_m
	if absf(at.x) > half + 2.0 or at.z < -1.0 or at.z > front + 2.0 or at.y > 12.0 or at.y < -size.y - 6.0:
		return Vector3.ZERO
	# From the top the way is back to the bench. From below it is along the face or away from it.
	if on_top:
		return Vector3(0.0, 0.0, -CLEAR_M - at.z)
	var aside := Vector3((half + CLEAR_M - absf(at.x)) * (signf(at.x) if at.x != 0.0 else 1.0), 0.0, 0.0)
	var away := Vector3(0.0, 0.0, front + CLEAR_M - at.z)
	return aside if aside.length() < away.length() else away
