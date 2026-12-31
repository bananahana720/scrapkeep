extends RefCounted

var ctx


func _init(ctx_ref) -> void:
	ctx = ctx_ref


func height_at(point: Vector3) -> float:
	var boss = ctx.get("boss")
	if ctx.flow != null and ctx.flow.in_arena and is_instance_valid(boss) and boss.has_method("ground_height_at"):
		return boss.ground_height_at(point)
	return ctx.terrain.height(point.x, point.z)


func height(x: float, z: float) -> float:
	var flow = ctx.flow
	if flow != null and flow.in_arena:
		return height_at(Vector3(x, 0.0, z))
	return ctx.terrain.height(x, z)


func heights(points: PackedVector2Array) -> PackedFloat64Array:
	var boss = ctx.get("boss")
	if ctx.flow != null and ctx.flow.in_arena and is_instance_valid(boss) and boss.has_method("ground_height_at"):
		return PackedFloat64Array()
	if not ctx.terrain.has_method("heights"):
		return PackedFloat64Array()
	return ctx.terrain.heights(points)


# Something new stands on the ground: whatever lies on it takes its seat again.
func surface_moved() -> void:
	if ctx.terrain.has_method("surface_moved"):
		ctx.terrain.surface_moved()


func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
	return Vector3(x, height(x, z) + clearance, z)


func on_water(point: Vector3) -> bool:
	if ctx.flow != null and ctx.flow.in_arena:
		return false
	return String(ctx.terrain.material_at(point).get("material", "")) == "water"


func world() -> int:
	if ctx.flow != null and ctx.flow.in_arena:
		return 0
	return ctx.terrain.world()


# Ground lower than this is open sky (stage_map.gd). -INF where there is none.
func sky_below() -> float:
	if (is_instance_valid(ctx.flow) and ctx.flow.in_arena) or not ctx.terrain.has_method("map"):
		return -INF
	var map = ctx.terrain.map()
	return map.sky_below() if map.has_method("sky_below") else -INF


# In a closed tube the ground is the tube's own wall, not the rock over it.
func ground_below(point: Vector3) -> float:
	return ctx.terrain.ground_below(point) if in_tube(point) else height(point.x, point.z)


func has_tubes() -> bool:
	return not (is_instance_valid(ctx.flow) and ctx.flow.in_arena) and ctx.terrain.has_method("has_tubes") and ctx.terrain.has_tubes()


func in_tube(point: Vector3) -> bool:
	return has_tubes() and ctx.terrain.in_tube(point)


# Whether a machine in this square needs nothing but the ground's height for its step (terrain.gd).
func firm_square(cx: int, cz: int, size: float, least: float) -> bool:
	var land: Object = ctx.terrain
	return not (is_instance_valid(ctx.flow) and ctx.flow.in_arena) and land.has_method("firm_square") and land.call("firm_square", cx, cz, size, least)


func firm_key() -> Vector3i:
	var land: Object = ctx.terrain
	return land.call("firm_key") if land.has_method("firm_key") else Vector3i.ZERO
