extends RefCounted
# Whether the ground has room for something that comes down on it.

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

# A solid lower than this lies flush enough to roll over.
const SILL_M := 0.5
const HITS := 32


# Whether nothing solid stands on the ground within `radius` of `at`, up to `high`, leaning with the slope. The ground
# itself, whatever a ball breaks by rolling into it, and anything that moves do not count.
static func clear(space: PhysicsDirectSpaceState3D, terrain, at: Vector2, radius: float, high: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var room := CylinderShape3D.new()
	room.radius = radius
	room.height = high - SILL_M
	query.shape = room
	query.collision_mask = ParkRecipes.WORLD_LAYER
	var tiles = terrain.park_ground(terrain.stage)
	if tiles is ParkTerrain:
		query.exclude = tiles.tile_rids()
	var ground: PackedFloat64Array = terrain.heights(PackedVector2Array([at, at + Vector2(radius, 0.0), at - Vector2(radius, 0.0),
		at + Vector2(0.0, radius), at - Vector2(0.0, radius)]))
	var up := Vector3(ground[2] - ground[1], 2.0 * radius, ground[4] - ground[3]).normalized()
	query.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), Vector3(at.x, ground[0], at.y) + up * (SILL_M + room.height * 0.5))
	for hit in space.intersect_shape(query, HITS):
		if hit.collider is StaticBody3D and not hit.collider.has_meta("destructible_id"):
			return false
	return true
