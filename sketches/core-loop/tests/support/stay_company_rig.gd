extends "res://tests/support/stay_rig.gd"

# What the tests of a stay's machines share: a fresh stage with the ball beside the place, and which machines have come.

# The Crown sends nobody in the first 10 s of a stage (src/world/crown_crews.gd).
const OPENING_S := 10.5
const COME_S := 6.0


func _hz() -> int:
	return Engine.physics_ticks_per_second


# A fresh stage with its opening over and the ball at rest beside the place.
func _beside(stage: int) -> Vector3:
	await _enter(stage, true)
	var hit: Vector3 = _place().hit_at()
	var at := _on_ground([hit.x, hit.z + 12.0]) + Vector3.UP * 1.2
	await _hold(at, _hz(), OPENING_S, func(): return false)
	return at


func _groups() -> Array:
	return g.ctx.terrain.map().park.stay_rows[0].company


# The machines of a step that stand in the park.
func _came(step: int) -> Array:
	var index := _groups().find_custom(func(group): return int(group.from_step) == step)
	return get_nodes_in_group("enemy").filter(func(enemy): return String(enemy.get_meta("called_by", "")).begins_with("stay_%d#" % index))


# Machines the place has called and that have not landed. The park sends its own all the time.
func _on_the_way() -> bool:
	return g.world.director.arrivals.any(func(arrival): return String(arrival.get("tag", "")).begins_with("stay_"))


func _of(step: int) -> Dictionary:
	return _groups().filter(func(group): return int(group.from_step) == step)[0]
