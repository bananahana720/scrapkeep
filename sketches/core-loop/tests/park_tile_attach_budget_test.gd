extends SceneTree

# Rule (dam f5773-5800 on the 4080, #499 rows): while a stage's terrain attaches during play, a
# frame starts a second collider tile only when the last tile's cost still fits the attach budget.
# A cold tile add is Jolt building its mesh shape (about 7 ms on the 4080); two a frame held the dam at
# 18 ms of _process for 50 frames. The rule is checked on ParkTerrain.tile_fits with set numbers
# (no wall clock). A played attach builds the shapes on the pool first (rule below). Fixture: a ParkTerrain at its tile step whose first two tiles
# carry a real tile's 12,800 triangles and the rest one each; the landing's finish (deadline -1)
# still adds every tile.

const T := preload("res://tests/support/t.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

var t := T.new("park_tile_attach_budget_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ground := _ground()

	var budget := ParkTerrain.ATTACH_BUDGET_USEC
	t.check("the first tile of a frame goes in while the deadline stands, however costly the last",
		ParkTerrain.tile_fits(0, 1000, 1000 + budget, 2 * budget) and not ParkTerrain.tile_fits(0, 1001 + budget, 1000 + budget, 0))
	t.check("a later tile goes in only when the last one's cost still fits",
		ParkTerrain.tile_fits(1, 2000, 1000 + budget, 1000) and not ParkTerrain.tile_fits(1, 2000, 1000 + budget, budget))
	t.check("never more than TILES_PER_FRAME a frame", not ParkTerrain.tile_fits(ParkTerrain.TILES_PER_FRAME, 0, budget, 0))

	# Rule (#512 4080 probe, w29 seed 3): a played attach adds no body until every tile's Jolt shape is built on the
	# pool. It makes TILES_PER_FRAME holders a step, starts the build on the step that makes the last, then puts the shapes of
	# TILES_PER_FRAME tiles a step into the body, built as they are (no Jolt build on the main thread).
	# The holder cap is wall-clock (SHAPE_BUDGET_USEC), so a loaded box may make fewer in a step; never more, never none.
	var steps := 0
	var odd_steps := 0
	while ground._next_shape < ParkTerrain.TILE_COUNT and steps < 2 * ParkTerrain.TILE_COUNT:
		var before: int = ground._next_shape
		ground._attach_step(1 << 62)
		steps += 1
		var made: int = ground._next_shape - before
		if made < 1 or made > ParkTerrain.TILES_PER_FRAME:
			odd_steps += 1
	t.check("a roomy step makes 1 to TILES_PER_FRAME holders and adds no body while shapes are made",
		odd_steps == 0 and ground._next_shape == ParkTerrain.TILE_COUNT and ground._next_tile == 0 and ground._shape_group != -1,
		"%d steps, %d outside 1-%d, %d tiles" % [steps, odd_steps, ParkTerrain.TILES_PER_FRAME, ground._next_tile])
	var waits := 0
	while ground._next_tile == 0 and waits < 10000:
		ground._attach_step(1 << 62)
		waits += 1
		if ground._next_tile == 0:
			await process_frame
	t.check("once the pool has built the shapes, a step adds TILES_PER_FRAME bodies and frees the build space",
		ground._next_tile == ParkTerrain.TILES_PER_FRAME and ground._shape_group == -1 and not ground._shape_space.is_valid(),
		"%d tiles" % ground._next_tile)
	var tile_steps := 1
	while ground.phase != ParkTerrain.Phase.READY and tile_steps < 2 * ParkTerrain.TILE_COUNT:
		ground._attach_step(1 << 62)
		tile_steps += 1
	# One more step than the tile frames: the ground reports built on a frame that adds no tile.
	t.check("frame by frame, the step drains every tile and reports the ground built a frame later",
		ground.phase == ParkTerrain.Phase.READY and ground.tile_count() == ParkTerrain.TILE_COUNT and tile_steps == ceili(float(ParkTerrain.TILE_COUNT) / ParkTerrain.TILES_PER_FRAME) + 1,
		"%d steps, %d tiles" % [tile_steps, ground.tile_count()])
	if ground.tile_count() == 0:
		quit(t.verdict())
		return
	var first: CollisionShape3D = ground.tile_shapes(0)[0]
	t.eq("the collider stores the bounds of the baked heightfield", first.shape.get_meta(ShapeBounds.BOUNDS, AABB()), _tile_bounds(0))
	t.check("a prebuilt tile carries its heights as built", first.shape is HeightMapShape3D and (first.shape as HeightMapShape3D).map_data == _full_tile(0) and ground._holders.all(func(h): return h == null))

	# The prebuilt tile collides as a cold one: rays down on the wave and across cell diagonals hit the same point and normal.
	var cold_twin := _ground()
	cold_twin._attach_step(-1)
	var space := root.get_world_3d().direct_space_state
	var ray_misses := 0
	for k in 40:
		var at := Vector3(1.3 + k * 3.7, 20.0, 0.7 + k * 3.9)
		var hits := []
		for other: Node3D in [cold_twin, ground]:
			var q := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 40.0)
			q.exclude = [other.tile_shapes(0)[0].get_parent().get_rid()]
			hits.append(space.intersect_ray(q))
		if hits[0].is_empty() or hits[1].is_empty() or hits[0]["position"] != hits[1]["position"] or hits[0]["normal"] != hits[1]["normal"]:
			ray_misses += 1
	t.eq("a prebuilt tile's rays hit exactly where a cold tile's do (40 rays)", ray_misses, 0)
	cold_twin.queue_free()
	ground.queue_free()

	# A swap that reads the stage mid-make (finish) adds every tile at once: made holders as they are, the rest cold.
	var mid := _ground()
	for i in 3:
		mid._attach_step(1 << 62)
	mid.finish()
	t.check("finish mid-make adds every tile and leaves no build behind",
		mid.phase == ParkTerrain.Phase.READY and mid.tile_count() == ParkTerrain.TILE_COUNT and mid._shape_group == -1 and not mid._shape_space.is_valid())
	mid.queue_free()

	# A stage freed while the pool builds its shapes waits for the build and frees the space (no RID leak at exit).
	var freed := _ground()
	while freed._shape_group == -1:
		freed._attach_step(1 << 62)
	freed.free()

	var landing := _ground()
	landing._attach_step(-1)
	t.check("the landing's finish adds every tile at once, whatever the cost",
		landing.phase == ParkTerrain.Phase.READY and landing.tile_count() == ParkTerrain.TILE_COUNT)
	landing.queue_free()

	# Rule (flume Warden prebuild on the 4080, #512 probe rows): the region maps rebuild colour
	# first, each after MAP_GAP_FRAMES of the play attach; the landing's finish waits for none.
	var maps := _ground()
	maps._next_map = 0
	maps.terrain3d = FakeTerrain.new()
	maps.add_child(maps.terrain3d)
	var steps_at: Array[int] = []
	for step in 4 * (ParkTerrain.MAP_GAP_FRAMES + 1):
		var before: int = maps.terrain3d.data.calls.size()
		maps._attach_step(1 << 62)
		if maps.terrain3d.data.calls.size() > before:
			steps_at.append(step)
	t.check("the play attach rebuilds colour, height, control, one a step", maps.terrain3d.data.calls == [2, 0, 1], str(maps.terrain3d.data.calls))
	var gap := ParkTerrain.MAP_GAP_FRAMES
	t.check("each map waits MAP_GAP_FRAMES steps first", steps_at == [gap, 2 * gap + 1, 3 * gap + 2], str(steps_at))
	# One that was spaced out all the way has nothing to send again.
	for step in 2 * ParkTerrain.TILE_COUNT:
		if maps.get(&"phase") == ParkTerrain.Phase.READY:
			break
		maps.call(&"_attach_step", 1 << 62)
		await process_frame
	var spaced_alone: bool = maps.get(&"phase") == ParkTerrain.Phase.READY and not _sends_again(maps)
	maps.queue_free()
	var finish := _ground()
	finish._next_map = 0
	var render := FakeTerrain.new()
	finish.terrain3d = render
	finish.add_child(render)
	var surface := FakeSurface.new()
	surface.maps = render.data
	var state := ParkTerrain.BuildState.new()
	state.surface = surface
	finish.set(&"_build", state)
	var calls := 0
	while finish.phase == ParkTerrain.Phase.ATTACHING and calls < 8:
		finish._attach_step(-1)
		calls += 1
	# What was rushed goes out once more: the maps in place, one every MAP_GAP_FRAMES pictures, then the rock colours.
	var rushed := _sends_again(finish)
	var sent: Array[String] = []
	for picture in 5 * gap:
		if not _sends_again(finish):
			break
		var maps_before := render.data.refills.size()
		var rock_before := surface.sent_after.size()
		finish.call(&"_send_again")
		if render.data.refills.size() > maps_before:
			sent.append("%d: map %d" % [picture + 1, render.data.refills[-1]])
		if surface.sent_after.size() > rock_before:
			sent.append("%d: rock" % (picture + 1))
	var want: Array[String] = ["%d: map 2" % gap, "%d: map 0" % (2 * gap), "%d: map 1" % (3 * gap), "%d: rock" % (4 * gap)]
	t.check("the landing's finish rebuilds every map without a wait, then sends maps and rock colours once more; a spaced attach does not",
		render.data.calls == [2, 0, 1] and finish.get(&"phase") == ParkTerrain.Phase.READY and calls == ParkTerrain.MAP_TYPES.size() and surface.sent_after == [calls, calls]
			and rushed and sent == want and not _sends_again(finish) and spaced_alone,
		"%d calls, rock colours after %s, rushed %s, sent again %s, spaced alone %s" % [calls, surface.sent_after, rushed, sent, spaced_alone])
	finish.queue_free()

	# The real add-on, in a slot no park has used yet and then in the same slot again.
	var slot := ParkTerrain.make_render(root, "Slot")
	for at: Vector2i in ParkTerrain.REGIONS:
		var region: Object = ClassDB.instantiate("Terrain3DRegion")
		region.set_region_size(ParkTerrain.REGION_SIZE)
		region.set_location(at)
		region.sanitize_maps()
		slot.data.add_region(region, false)
	t.check("a new slot has no maps", _maps_of(slot).all(func(map: RID) -> bool: return not map.is_valid()))
	var next := ParkTerrain.renew_map(slot.data, 0)
	var made := _maps_of(slot)
	t.check("its first call makes all three", made.all(func(map: RID) -> bool: return map.is_valid()), str(made))
	t.eq("so none of them is asked for again", next, ParkTerrain.MAP_TYPES.size())
	next = 0
	while next < ParkTerrain.MAP_TYPES.size():
		next = ParkTerrain.renew_map(slot.data, next)
	var renewed := _maps_of(slot)
	var slot_data: Object = slot.get(&"data")
	for at in ParkTerrain.MAP_TYPES.size():
		ParkTerrain.refill_map(slot_data, at)
	t.check("the next park in that slot gets three of its own, and a refill keeps them and leaves no region edited",
		range(3).all(func(i: int) -> bool: return renewed[i].is_valid() and renewed[i] != made[i]) and _maps_of(slot) == renewed and _edited(slot_data) == 0, str(renewed))
	slot.queue_free()
	await process_frame
	quit(t.verdict())


func _sends_again(ground: Node3D) -> bool:
	return RenderingServer.frame_post_draw.is_connected(Callable(ground, &"_send_again"))


func _edited(data: Object) -> int:
	var regions: Array = data.call(&"get_regions_active")
	return regions.filter(func(region: Object) -> bool: return region.call(&"is_edited")).size()


func _maps_of(render: Node3D) -> Array[RID]:
	return [render.data.get_color_maps_rid(), render.data.get_height_maps_rid(), render.data.get_control_maps_rid()]


# A slot that already carried a park.
class FakeMaps:
	extends RefCounted
	var calls: Array = []
	var refills: Array[int] = []
	var held := PlaceholderTexture2D.new()
	func get_height_maps_rid() -> RID:
		return held.get_rid()
	func get_regions_active() -> Array:
		return []
	func update_maps(type: int, all_regions: bool, _generate_mips: bool) -> void:
		if all_regions:
			calls.append(type)
		else:
			refills.append(type)


# Notes how many maps had gone out at each call.
class FakeSurface:
	extends RefCounted
	var maps: FakeMaps
	var sent_after: Array[int] = []
	func send_again() -> void:
		sent_after.append(maps.calls.size())
	func release() -> void:
		pass


class FakeTerrain:
	extends Node3D
	var data := FakeMaps.new()


func _ground() -> Node3D:
	var ground: Node3D = ParkTerrain.new()
	root.add_child(ground)
	ground._tiles_root = Node3D.new()
	ground.add_child(ground._tiles_root)
	ground._next_region = ground._regions.size()
	ground._next_map = ParkTerrain.MAP_TYPES.size()
	ground.phase = ParkTerrain.Phase.ATTACHING
	for i in ParkTerrain.TILE_COUNT:
		var pos := Vector3((float(i) + 0.5) * ParkTerrain.TILE_M, 0.0, 0.5 * ParkTerrain.TILE_M)
		var tile := ParkTerrain.CollisionTile.new(ParkTerrain.TILE_SIDE, ParkTerrain.TILE_SIDE, _full_tile(i), pos, _tile_bounds(i)) if i < 2 \
			else ParkTerrain.CollisionTile.new(2, 2, PackedFloat32Array([0.0, 0.0, 0.0, 0.0]), pos, AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 0.001, 1.0)))
		ground._collision_tiles.append(tile)
	return ground


# A tile's worth of the grid's heights (81 by 81 vertices), on a gentle wave.
func _full_tile(_index: int) -> PackedFloat32Array:
	var side := ParkTerrain.TILE_SIDE
	var data := PackedFloat32Array()
	data.resize(side * side)
	for j in side:
		var row := j * side
		for i in side:
			data[row + i] = sin(i * 0.3)
	return data


func _tile_bounds(index: int) -> AABB:
	var data := _full_tile(index)
	var lo := INF
	var hi := -INF
	for h in data:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	var span := float(ParkTerrain.TILE_CELLS)
	return AABB(Vector3(-span * 0.5, lo, -span * 0.5), Vector3(span, maxf(hi - lo, 0.001), span))
