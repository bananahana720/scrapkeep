extends "res://src/combat/creature_counter.gd"

# A machine that strikes up through the floor. A ball at cruise or faster is gone before a strike at its place comes up.
# So the strike goes where that ball will be, and its ring stands there for so long first: whoever reads the ground
# steers round it or jumps it.

const FloorRule := preload("res://src/combat/floor_rule.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")

const HEAD_OFF_WARN := 1.2
const HEAD_OFF_REACH := 30.0
# The spot must lie on the ball's own floor, no more than this over or under it.
const HEAD_OFF_STEP := 4.0
# One of them at a time heads a ball off, and the next only once that one may strike again.
const HEADING_OFF := &"heading_off"


func setup(target_ref: Variant, terrain_ref: Variant, root_ref: Variant, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	remove_from_group(HEADING_OFF)
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)


# One that is held or hauls something may strike again and does not ask: it keeps nobody waiting.
func has_the_turn() -> bool:
	return phase != Phase.ROAM or _rest > 0.0


func _is_fast() -> bool:
	return _player() != null and _player().speed_tier() >= SpeedTier.CRUISE


# Whether a ring can come up in time before this fast ball, and nobody else's does.
func _may_head_off() -> bool:
	return FloorRule.on_floor(_player().state) and not get_tree().get_nodes_in_group(HEADING_OFF).any(func(other: Node) -> bool: return other.call(&"has_the_turn")) and _reaches(_crossing())


# Where a ball that keeps its speed and its turn will be when the ring is full.
func _crossing() -> Vector3:
	return _floor_point(PackPressure.predict(target, HEAD_OFF_WARN))


func _reaches(spot: Vector3) -> bool:
	var ball := _floor_point(_real_ball())
	return Vector2(spot.x - global_position.x, spot.z - global_position.z).length() <= HEAD_OFF_REACH and absf(spot.y - ball.y) <= HEAD_OFF_STEP


func _floor_point(point: Vector3) -> Vector3:
	point.y = Telegraph.ground_under(terrain, point) if terrain != null else point.y - half_height
	return point
