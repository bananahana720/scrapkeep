extends "res://tests/rivet_kit_test.gd"

# Hitch guard (#73, 2026-10-18). A park shares one Shape3D across many colliders. Keyed by shape
# alone, the terrain warm-up rebuilt every placement each cycle: 100 to 175 ms physics ticks
# every 0.5 s while Rivet stood still (the revert of 8e40be12). Keyed by shape and transform, a
# standing Rivet's warm-up finds everything cached after the first cycle. Counts, not times, so
# it holds on any machine. Expected: 15 checks, including the count assertion.
# 2026-11-11 (speed pass): a park's convex wedges share point lists, so their faces are searched
# once per point list; the kept faces equal a fresh search, and another wedge gets its own.
# 2026-11-13 (board #934): a wedge not searched yet is searched on the terrain worker. On the main
# thread the warm-up meeting a stage's new wedges held one tick for 400 to 900 ms on the 4080.

const PlayerBall := preload("res://src/movement/player_ball.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const PLACEMENTS := 24
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const CYCLES := 10
# Misses per warm-up cycle allowed once warm: none are expected; one covers a stray body.
const MISSES_PER_CYCLE_MAX := 1


func _initialize() -> void:
	_t = T.new("rivet_warm_hitch_test")
	_expected_checks = 34
	super._initialize()


func _park() -> Shape3D:
	var shared := BoxShape3D.new()
	shared.size = Vector3(4.0, 1.0, 4.0)
	var centre: Vector3 = _player.ball_position()
	for i in PLACEMENTS:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var collision := CollisionShape3D.new()
		collision.shape = shared
		body.add_child(collision)
		_game.add_child(body)
		body.global_position = centre + Vector3(-30.0 + 5.0 * float(i % 12), -0.5, -8.0 - 6.0 * float(i / 12))
	await physics_frame
	await physics_frame
	return shared


# Builds started over `CYCLES` further warm-up cycles after the first; the first's builds too.
func _stand(kit_terrain: TerrainFaces) -> Dictionary:
	_kit.terrain.finish()
	_kit.terrain = kit_terrain
	var before := kit_terrain.builds
	var cycles_before: int = _kit.warm_cycles
	_kit.warm_cycle()
	var first := kit_terrain.builds - before
	var warm := kit_terrain.builds
	for i in CYCLES:
		await physics_frame
		_kit.warm_cycle()
	return {"first": first, "later": kit_terrain.builds - warm, "cycles": _kit.warm_cycles - cycles_before - 1}


func _run() -> void:
	await _boot()
	_t.check("the stand is Rivet's, so the warm-up runs", _kit._rivet())
	await _park()
	var good := TerrainFaces.new()
	var kept: Dictionary = await _stand(good)
	_t.check("the first cycle caches every placement", int(kept["first"]) >= PLACEMENTS, "%d builds" % int(kept["first"]))
	_t.check("later cycles run", int(kept["cycles"]) == CYCLES, str(kept))
	_t.check("a standing Rivet's later cycles miss nothing (bound %d a cycle)" % MISSES_PER_CYCLE_MAX, int(kept["later"]) <= MISSES_PER_CYCLE_MAX * CYCLES, "%d builds in %d cycles, %d first, %d cached reads" % [int(kept["later"]), CYCLES, int(kept["first"]), good.hits])
	_t.check("the cache is read, not rebuilt", good.hits >= PLACEMENTS * CYCLES, "%d hits" % good.hits)
	good.finish()
	# Planted control: the old keying, one build per shape. The same park must trip the bound.
	var old := TerrainFaces.new()
	old.keep_one_placement = true
	var thrash: Dictionary = await _stand(old)
	_t.check("control: one-placement keying rebuilds every cycle", int(thrash["later"]) > MISSES_PER_CYCLE_MAX * CYCLES, "%d builds in %d cycles" % [int(thrash["later"]), CYCLES])
	_t.check("control: it rebuilds a park's worth a cycle", int(thrash["later"]) >= (PLACEMENTS - 1) * CYCLES, "%d builds" % int(thrash["later"]))
	old.finish()
	_wedge_faces()
	_new_wedge_off_main()
	await _shape_queries()
	await _live_colliders()
	await _closed_mesh_unsearched()
	_finish()


func _shape_queries() -> void:
	var centre: Vector3 = _player.ball_position()
	var area := Area3D.new()
	area.collision_layer = 1
	var area_col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.0
	area_col.shape = sphere
	area.add_child(area_col)
	_game.add_child(area)
	area.global_position = centre
	var container := Node3D.new()
	var far_mesh := MeshInstance3D.new()
	far_mesh.mesh = BoxMesh.new()
	far_mesh.position = Vector3(500.0, 0.0, 500.0)
	container.add_child(far_mesh)
	var near_mesh := MeshInstance3D.new()
	near_mesh.mesh = BoxMesh.new()
	near_mesh.position = Vector3(-40.0, 0.0, -40.0)
	container.add_child(near_mesh)
	var conc_body := StaticBody3D.new()
	conc_body.collision_layer = 1
	var conc_col := CollisionShape3D.new()
	var conc := ConcavePolygonShape3D.new()
	conc.set_faces(PackedVector3Array([Vector3(-42.0, 0.0, -42.0), Vector3(-38.0, 0.0, -42.0), Vector3(-40.0, 2.0, -38.0)]))
	conc_col.shape = conc
	conc_body.add_child(conc_col)
	container.add_child(conc_body)
	_game.add_child(container)
	await physics_frame
	var area_shapes: Array = _kit.world_shapes_in(AABB(centre - Vector3.ONE * 4.0, Vector3.ONE * 8.0), false)
	var area_hit := area_shapes.any(func(item): return item[0] == sphere)
	_t.check("the cut ignores areas on the world layer", not area_hit)
	var conc_shapes: Array = _kit.world_shapes_in(AABB(Vector3(-45.0, -5.0, -45.0), Vector3.ONE * 10.0), true)
	var conc_hit := conc_shapes.any(func(item): return item[0] == conc)
	_t.check("ConcavePolygonShape3D under multi-mesh container indexes by own faces", conc_hit)
	var anim := AnimatableBody3D.new()
	anim.collision_layer = 1
	var anim_col := CollisionShape3D.new()
	var anim_box := BoxShape3D.new()
	anim_box.size = Vector3(2.0, 2.0, 2.0)
	anim_col.shape = anim_box
	anim.add_child(anim_col)
	_game.add_child(anim)
	anim.global_position = centre
	await physics_frame
	_kit.world_shapes_in(AABB(centre - Vector3.ONE * 4.0, Vector3.ONE * 8.0), false)
	anim_box.size = Vector3(5.0, 2.0, 5.0)
	await physics_frame
	var after: Array = _kit.world_shapes_in(AABB(Vector3(-45.0, -5.0, -45.0), Vector3.ONE * 10.0), true)
	_t.check("resizing a moving box keeps the static triangles available", after.any(func(item): return item[0] == conc))
	var char_parent := CharacterBody3D.new()
	var child_static := StaticBody3D.new()
	char_parent.add_child(child_static)
	_t.check("StaticBody3D under CharacterBody3D is classified as moving", _kit._moves(child_static))
	char_parent.free()
	anim.queue_free()
	_game.ctx.events.stage_content_cleared.emit("test")
	area.queue_free()
	container.queue_free()
	await physics_frame
	var cleared: Array = _kit.world_shapes_in(AABB(Vector3(-45.0, -5.0, -45.0), Vector3.ONE * 10.0), true)
	_t.check("stage change drops the old terrain", not cleared.any(func(item): return item[0] == conc))


# A ring of 16 points: a new wedge, searched on a worker once however many placements meet it.
func _new_wedge_off_main() -> void:
	var points := PackedVector3Array()
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.0137
		points.append(Vector3(cos(a) * 3.0, 0.0, sin(a) * 3.0))
		points.append(Vector3(cos(a) * 2.0, 1.7, sin(a) * 2.0))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var place := Transform3D(Basis.IDENTITY, Vector3(40.0, 0.0, 0.0))
	var faces := TerrainFaces.new()
	_kit.terrain.finish()
	_kit.terrain = faces
	var searches: int = SectorCarver.convex_searches
	var on_main: int = SectorCarver.convex_searches_on_main
	var entry: Dictionary = _kit._terrain_entry(shape, place)
	for i in 6:
		_kit._terrain_entry(shape, Transform3D(Basis.IDENTITY, Vector3(50.0 + 6.0 * float(i), 0.0, 0.0)))
	faces.finish()
	_t.check("seven placements of a new wedge search it once", SectorCarver.convex_searches - searches == 1, "%d searches" % (SectorCarver.convex_searches - searches))
	_t.check("a new wedge is searched on the worker, not in the warm-up's tick", SectorCarver.convex_searches_on_main == on_main,
		"%d on the main thread" % (SectorCarver.convex_searches_on_main - on_main))
	_t.check("its build is readable once the worker is done", faces.readable(entry))
	var fresh: Array = SectorCarver.convex_faces_uncached(points).map(func(face): return (face as Array).map(func(v): return place * v))
	_t.check("the worker's faces equal a fresh search in world space", var_to_str(entry["result"]["faces"]) == var_to_str(fresh),
		"%d vs %d faces" % [(entry["result"]["faces"] as Array).size(), fresh.size()])
	faces.finish()


func _wedge_faces() -> void:
	var wedge := PackedVector3Array([Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, 3), Vector3(4, 0, 3),
		Vector3(0, 2, 0), Vector3(4, 2, 0)])
	var other := PackedVector3Array(wedge)
	other[4] = Vector3(0, 3, 0)
	other[5] = Vector3(4, 3, 0)
	var first: Array = SectorCarver.convex_faces(wedge)
	_t.check("a wedge's faces are searched once per point list", is_same(first, SectorCarver.convex_faces(PackedVector3Array(wedge))))
	_t.check("the kept faces equal a fresh search", var_to_str(first) == var_to_str(SectorCarver.convex_faces_uncached(wedge)) and first.size() == 5,
		"%d faces" % first.size())
	var second: Array = SectorCarver.convex_faces(other)
	_t.check("another wedge gets its own faces", not is_same(first, second)
		and var_to_str(second) == var_to_str(SectorCarver.convex_faces_uncached(other)) and var_to_str(second) != var_to_str(first))


func _live_colliders() -> void:
	var base := Vector3(0, 1440, 0)
	var box := AABB(base - Vector3.ONE * 8.0, Vector3.ONE * 16.0)
	var group := Node3D.new()
	_game.add_child(group)
	group.position = base
	var shared := BoxShape3D.new()
	var mover := StaticBody3D.new()
	var owner := mover.create_shape_owner(mover)
	mover.shape_owner_add_shape(owner, shared)
	mover.position.x = 320.0
	group.add_child(mover)
	var far := mover.create_shape_owner(mover)
	mover.shape_owner_set_transform(far, Transform3D(Basis.IDENTITY, Vector3.RIGHT * 160.0))
	mover.shape_owner_add_shape(far, shared)
	await physics_frame
	_t.eq("distant shapes start outside the cut", _kit.world_shapes_in(box, true).size(), 0)
	mover.position.x = 0.0
	await physics_frame
	_t.eq("a moving wall crosses into the cut without its far child", _kit.world_shapes_in(box, true).size(), 1)
	mover.shape_owner_set_disabled(owner, true)
	await physics_frame
	_t.eq("a disabled wall leaves the cut", _kit.world_shapes_in(box, true).size(), 0)
	mover.shape_owner_set_disabled(owner, false)
	for i in 144:
		var body := StaticBody3D.new()
		body.shape_owner_add_shape(body.create_shape_owner(body), shared)
		body.position = Vector3(i % 12 - 6, 0, i / 12 - 6)
		group.add_child(body)
	await physics_frame
	_t.eq("one cut sees all 145 placements", _kit.world_shapes_in(box, true).size(), 145)
	var slab := StaticBody3D.new()
	var mesh := ConcavePolygonShape3D.new()
	var triangles := PackedVector3Array()
	for i in 144:
		var v := Vector3(i % 12 - 6, -1.0, i / 12 - 6)
		triangles.append_array(PackedVector3Array([v, v + Vector3.RIGHT, v + Vector3.BACK]))
	mesh.set_faces(triangles)
	slab.shape_owner_add_shape(slab.create_shape_owner(slab), mesh)
	group.add_child(slab)
	await physics_frame
	var with_slab: Array = _kit.world_shapes_in(box, true)
	_t.eq("a dense tile counts once", with_slab.filter(func(row): return row[0] == mesh).size(), 1)
	_t.eq("tile triangles cannot hide the other shapes", with_slab.size(), 146)
	ShapeBounds.remember(mesh, ShapeBounds.vertices(triangles))
	var away := Transform3D(Basis.IDENTITY, Vector3.RIGHT * 80.0) * triangles
	mesh.set_faces(away)
	_t.eq("a changed tile loses its baked bounds", ShapeBounds.of(mesh), ShapeBounds.vertices(away))
	_t.eq("the next cut sees the reshaped terrain", _kit.world_shapes_in(box, true).size(), 145)
	var edge := AABB(base + Vector3(9.0, -1.0, -8.0), Vector3(2.0, 2.0, 16.0))
	_t.eq("the pile starts outside the next cut", _kit.world_shapes_in(edge, true).size(), 0)
	shared.size.x = 10.0
	_t.eq("a shared shape invalidates every affected body", _kit.world_shapes_in(edge, true).size(), 12)
	group.queue_free()


# A closed mesh brings its faces along: neither a new body nor the warm-up may search its corners.
func _closed_mesh_unsearched() -> void:
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	var plain := PackedVector3Array()
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.0291
		lower.append_array([Vector3(cos(a) * 2.3, 0.0, sin(a) * 2.3)])
		upper.append_array([Vector3(cos(a) * 1.6, 1.3, sin(a) * 1.6)])
		plain.append_array([Vector3(cos(a) * 1.9, 0.0, sin(a) * 1.9), Vector3(cos(a) * 1.2, 1.1, sin(a) * 1.2)])
	var triangles := PackedVector3Array()
	for i in 8:
		var j := (i + 1) % 8
		triangles.append_array(PackedVector3Array([lower[i], lower[j], upper[j], lower[i], upper[j], upper[i]]))
	for i in range(1, 7):
		triangles.append_array(PackedVector3Array([lower[0], lower[i + 1], lower[i], upper[0], upper[i], upper[i + 1]]))
	var closed := ShapeBounds.closed_mesh(triangles)
	var ordinary := ConvexPolygonShape3D.new()
	ordinary.points = plain
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var closed_col := CollisionShape3D.new()
	closed_col.shape = closed
	body.add_child(closed_col)
	var ordinary_col := CollisionShape3D.new()
	ordinary_col.shape = ordinary
	body.add_child(ordinary_col)
	var kit: Kit = _kit
	var ball: PlayerBall = _player
	var game: Node = _game
	kit.terrain.finish()
	var faces := TerrainFaces.new()
	kit.terrain = faces
	var _shapes := kit.world_shapes_in(AABB(ball.ball_position(), Vector3.ONE), true)
	game.add_child(body)
	body.global_position = ball.ball_position() + Vector3(6.0, 0.0, -6.0)
	await physics_frame
	kit.step(1.0 / Engine.physics_ticks_per_second)
	kit.ahead.join()
	var _a := _t.check("a new body's ordinary convex shape is searched ahead", SectorCarver.convex_kept(ordinary.points))
	var _b := _t.check("a new body's closed mesh is not searched", not SectorCarver.convex_kept(closed.points))
	kit.warm_cycle()
	kit.ahead.join()
	var _c := _t.check("the warm-up does not search a closed mesh", not SectorCarver.convex_kept(closed.points))
	var entry: Dictionary = faces.cached(closed, body.global_transform)
	var _d := _t.check("the warm-up builds the closed mesh's terrain from its own triangles", not entry.is_empty() and faces.readable(entry))
	faces.finish()
	body.queue_free()
