extends SceneTree

# Rule (KB4b, the KB4 merge's follow-up in docs/decisions.tsv): the next park stage's build
# starts when the current stage's Warden is engaged (world.gd hears warden_engaged and calls
# terrain.prepare(stage + 1)), not on the landing, so the launch finds it built and the landing
# starts no second build; a stage with no Warden starts it when its gates open. When terrain
# frees a park stage, world.gd drops that stage's cached Contraptions node, so the next park
# stage and a rebuilt stage each get a fresh one.
# Fixture: a three-stage table of park_test (park_swap_test's), a World node wired to the
# terrain and a real event bus without the rest of the game. No check here is timed.

const Augments := preload("res://src/movement/augments.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const RivetKit := preload("res://src/combat/rivet_kit.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const World := preload("res://src/world/world.gd")
const Flow := preload("res://src/core/flow.gd")
const Context := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 1, "map": "park_test"}, {"stage": 2, "world": 1, "map": "park_test"},
	{"stage": 3, "world": 1, "map": "park_test"}]}
# A build runs on worker threads, so its wait is counted in real time: a frame without a picture is over in 0.06 ms, and
# thousands of them pass before a thread has read one file. These are 6000 pictures at 90 a second.
const BUILD_MS_MAX := 66000

var t := T.new("park_prepare_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	# Terrain3D follows the active camera; without one it prints an ERROR line.
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var events := GameEvents.new()
	root.add_child(events)
	var ctx := Context.new()
	ctx.events = events
	ctx.run = RunState.new(events)
	ctx.tuning = Tuning.new()
	var flow := Flow.new()
	flow.ctx = ctx
	flow.state = Flow.BEACON
	holder.add_child(flow)
	ctx.flow = flow
	var terrain = Terrain.new(TABLE)
	SimClock.ticks = false
	terrain.build(holder)
	ctx.terrain = terrain
	var first_scatter = terrain.geometry_root(1).get_node_or_null("GroundScatter")
	t.check("played: stage 1's scatter builds on worker threads", first_scatter != null and not first_scatter.is_ready())
	for n in 3:
		await process_frame
	var world := World.new()
	world.ctx = ctx
	world.terrain = terrain
	# Without the hooks the checks below still run, so a red run names each broken rule.
	if t.check("world.gd wires the terrain's prepare and free hooks", world.has_method("_wire_terrain") and terrain.has_signal("stage_freed")):
		_wire(world)

	ctx.root = holder
	var probe := RivetKit.new()
	probe.ctx = ctx
	holder.add_child(probe)
	probe.set_physics_process(false)

	# Landing on stage 1 builds nothing for stage 2 yet.
	ctx.run.stage = 1
	terrain.use(1)
	world._add_contraptions()
	var first: Node = world.contraptions.get(1)
	t.check("stage 1 carries its contraptions", first != null and is_instance_valid(first))
	t.check("landing on stage 1 does not start stage 2's build", terrain.park_ground(2) == null)

	# The Warden wakes on stage 1: stage 2's build starts at that moment.
	var around := AABB(Vector3(-900, -900, -900), Vector3.ONE * 1800)
	var first_shape: Shape3D = terrain.park_ground(1).tile_shapes(0)[0].shape
	var live: Array = probe.world_shapes_in(around, true)
	t.check("Rivet can see the first park", live.any(func(item): return item[0] == first_shape))
	events.warden_engaged.emit(1)
	var second_ground = terrain.park_ground(2)
	t.check("warden_engaged on stage 1 starts stage 2's build", second_ground != null and holder.get_node_or_null("Stage2") != null)
	t.check("stage 2 builds on worker threads (not done on the spot)", second_ground != null and not second_ground.is_ready())
	events.warden_engaged.emit(1)
	t.check("a second engage starts no second build", terrain.park_ground(2) == second_ground)
	await _wait_ready(terrain, 2)
	t.check("stage 2 finished before the launch", terrain.is_ready(2))
	var pending_area := AABB(around.position + second_ground.global_position, around.size)
	t.check("Rivet ignores the park building below the fight", probe.world_shapes_in(pending_area, true).is_empty())
	probe.free()
	# Built ahead on worker threads, its contraptions follow the ground a device a frame
	# (world._process), so none of them lands in the entry frame.
	t.check("stage 2's contraptions start once its ground is built", world._building.has(2) and not world.contraptions.has(2))
	var ahead: Node = world._building.get(2)
	for n in 5:
		world._process(0.0)
	t.check("they wait while the stage is not calm (the Warden fight)", ahead != null
		and ahead._unbuilt.size() == ahead.map.contraptions.size())
	var rows = terrain.park_rows(2)
	await _until(func() -> bool: return rows == null or rows.phase != rows.Phase.LOADING, BUILD_MS_MAX)
	for frame in 8:
		await process_frame
	t.check("the next park loads during combat without placing its scenery in the fight", rows != null
		and rows.phase == rows.Phase.BUILDING and rows.get_child_count() == 0)
	flow.state = Flow.GATES
	await process_frame
	BuildBudget.record(BuildBudget.FRAME_BUDGET_USEC)
	var builders_before: int = int(BuildBudget.stats()["active_builders"])
	var parts_before: int = ahead.get_child_count()
	world._process(0.0)
	t.check("stage 2's contraptions yield when the shared frame budget is spent",
		not world.contraptions.has(2) and ahead.unbuilt()
		and int(BuildBudget.stats()["active_builders"]) == builders_before
		and ahead.get_child_count() == parts_before and ahead._unbuilt.size() == ahead.map.contraptions.size())
	var calls := 0
	while world._building.has(2) and calls < 100:
		await process_frame
		world._process(0.0)
		calls += 1
	t.check("stage 2's contraptions add a device a frame, then join the cache",
		ahead != null and world.contraptions.get(2) == ahead and calls == ahead.map.contraptions.size() + 1, "%d frames" % calls)

	await _until(func() -> bool: return terrain.rows_ready(2), BUILD_MS_MAX)
	t.check("the loaded scenery joins the park when the gates open", terrain.rows_ready(2)
		and rows.get_child_count() > 0 and rows == terrain.park_rows(2))

	# The launch lands on stage 2: the ground already built is the one used, and no build of
	# stage 3 starts on the landing.
	var start: Vector3 = terrain.spawn_point(2)
	t.check("parked ground, scenery and late devices have no collision", _parked(terrain.geometry_root(2)))
	await physics_frame
	t.check("Jolt cannot hit the parked ground", _ground_hit(holder, start + Vector3.DOWN * Terrain.PARK_DEPTH) == null)
	await process_frame
	ctx.run.stage = 2
	terrain.use(2)
	var handles: Array = ahead.bite_bodies()
	t.check("landing restores all four grapple handles", handles.size() == 4
		and handles.all(func(body):
			return body.collision_layer == Augments.GRAPPLE_HANDLE_MASK and not body.get_child(0).disabled))
	probe = RivetKit.new()
	probe.ctx = ctx
	holder.add_child(probe)
	probe.set_physics_process(false)
	var after: Array = probe.world_shapes_in(around, true)
	var next_holder: CollisionShape3D = second_ground.tile_shapes(0)[0]
	var next_shape: Shape3D = next_holder.shape
	t.check("Rivet can see the new ground", after.any(func(item): return item[0] == next_shape))
	t.check("Rivet ignores the old ground while it unloads", not after.any(func(item): return item[0] == first_shape))
	var expected_bounds: AABB
	if next_shape is HeightMapShape3D:
		var hm := next_shape as HeightMapShape3D
		var lo := INF
		var hi := -INF
		for v in hm.map_data:
			if not is_nan(v):
				lo = minf(lo, v)
				hi = maxf(hi, v)
		var sx := float(hm.map_width - 1)
		var sz := float(hm.map_depth - 1)
		expected_bounds = AABB(Vector3(-sx * 0.5, lo, -sz * 0.5), Vector3(sx, maxf(hi - lo, 0.001), sz))
	else:
		expected_bounds = ShapeBounds.vertices((next_shape as ConcavePolygonShape3D).get_faces())
	t.eq("tile bounds match the collision heightfield", ShapeBounds.of(next_shape), expected_bounds)
	var world_box: AABB = next_holder.transform * ShapeBounds.of(next_shape)
	t.check("tile spans 160 m in world space", absf(world_box.size.x - 160.0) < 0.01 and absf(world_box.size.z - 160.0) < 0.01, str(world_box.size))
	probe.free()
	t.check("landing on stage 2 uses the ground built at the engage", terrain.park_ground(2) == second_ground)
	t.check("landing on stage 2 starts no build of stage 3", terrain.park_ground(3) == null)
	t.check("stage 1 left memory", terrain.park_ground(1) == null)
	t.check("the freed stage 1's Contraptions node left the cache", not world.contraptions.has(1) and world.contraptions.get(1) == null)
	world._add_contraptions()
	var second: Node = world.contraptions.get(2)
	t.check("stage 2 has its own fresh Contraptions node", second != null and is_instance_valid(second) and second != first
		and terrain.geometry_root(2).is_ancestor_of(second))

	# A second consecutive park stage: a stage with no Warden starts the next build when its
	# gates open, and freeing stage 2 drops its node too.
	await physics_frame
	await physics_frame
	var hit := _ground_hit(holder, start)
	t.check("Jolt sees the prepared ground on entry", hit != null and terrain.geometry_root(2).is_ancestor_of(hit))
	await process_frame
	events.flow_changed.emit("gates")
	var third_ground = terrain.park_ground(3)
	t.check("the gates opening on stage 2 start stage 3's build", third_ground != null)
	flow.state = Flow.STAGE
	await _wait_ready(terrain, 3)
	ctx.run.stage = 3
	terrain.use(3)
	t.check("landing on stage 3 uses the ground built before the launch", terrain.park_ground(3) == third_ground)
	t.check("the freed stage 2's Contraptions node left the cache", not world.contraptions.has(2))
	var pending: Node = world._building.get(3)
	var partial: bool = pending != null and pending.unbuilt()
	world._add_contraptions()
	var third: Node = world.contraptions.get(3)
	t.check("stage 3 has a fresh Contraptions node", third != null and is_instance_valid(third) and third != second and third != first)
	t.check("landing finishes the contraptions still building ahead", partial and third == pending and not third.unbuilt()
		and not world._building.has(3))
	events.warden_engaged.emit(3)
	t.check("engaging on the table's last stage asks for no stage past it", terrain.range_errors.is_empty(), str(terrain.range_errors.keys()))

	# A new run back on stage 1 rebuilds stage 1: its contraptions are rebuilt, never the freed node.
	await process_frame
	ctx.run.stage = 1
	terrain.use(1)
	t.check("the new run frees stage 3 and drops its node", terrain.park_ground(3) == null and not world.contraptions.has(3))
	world._add_contraptions()
	var again: Node = world.contraptions.get(1)
	t.check("the rebuilt stage 1 has a fresh, live Contraptions node", again != null and is_instance_valid(again) and again != first
		and terrain.geometry_root(1).is_ancestor_of(again))
	var menu := Node3D.new()
	holder.add_child(menu)
	await _check_background_builds(menu)
	menu.queue_free()
	await _check_win_goes_on(holder)
	await _check_tick_builds(holder)
	_finish(holder, events, world)


# A bot run (SimClock.ticks) builds a prepared park stage whole in the frame prepare() is called,
# so the tick it lands on is the same on every run whatever the CPU load.
func _check_background_builds(parent: Node3D) -> void:
	var terrain := Terrain.new(TABLE)
	terrain.build(parent, true)
	var first = terrain.park_ground(1)
	var exposed: bool = first.terrain3d.visible
	var started_at := Time.get_ticks_msec()
	while not first.is_ready() and Time.get_ticks_msec() - started_at < BUILD_MS_MAX:
		exposed = exposed or first.terrain3d.visible
		await process_frame
	t.check("the menu shows the park only after attachment", not exposed and first.is_ready() and first.terrain3d.visible)
	for phase in [first.Phase.LOADING, first.Phase.BUILDING, first.Phase.ATTACHING]:
		terrain.prepare(3)
		var ahead = terrain.park_ground(3)
		if phase != first.Phase.LOADING:
			await _until(func() -> bool: return ahead.phase == phase and ahead.has_active_workers(), BUILD_MS_MAX)
		var started: bool = ahead.phase == phase and ahead.has_active_workers()
		var slot: Node3D = ahead.terrain3d
		terrain.use(1)
		print("park_prepare_test: cancelled ", ahead.Phase.keys()[phase], " in ", terrain.last_use_usec, " us")
		t.check("switching away during %s settles work before the root retires" % ahead.Phase.keys()[phase],
			started and terrain.park_ground(3) == null and not ahead.has_active_workers())
		t.check("a released render slot has no visible or stale regions",
			not slot.visible and slot.data.get_region_count() == 0)
		await process_frame


# The world's hooks for a park built ahead, without the rest of its start.
func _wire(world: Node) -> void:
	world._wire_terrain()


# A boss is fought in an arena, which stops every park. The win lets the next park go on with its building, still out of
# sight, so that less of it is left for the picture in which the ball comes in. After the last win nothing is built.
func _check_win_goes_on(holder: Node3D) -> void:
	var place := Node3D.new()
	holder.add_child(place)
	var events := GameEvents.new()
	place.add_child(events)
	var ctx := Context.new()
	ctx.events = events
	ctx.run = RunState.new(events)
	ctx.tuning = Tuning.new()
	ctx.root = place
	var flow := Flow.new()
	flow.ctx = ctx
	ctx.flow = flow
	place.add_child(flow)
	var terrain := Terrain.new(TABLE)
	terrain.build(place)
	ctx.terrain = terrain
	var world := World.new()
	world.ctx = ctx
	world.terrain = terrain
	_wire(world)
	ctx.run.stage = 1
	flow.state = Flow.BEACON
	terrain.use(1)
	events.warden_engaged.emit(1)
	t.check("before the arena the next park has its ground and has read its rows", await _until(func() -> bool:
		var read = terrain.park_rows(2) if terrain.is_ready(2) else null
		return read != null and read.phase == read.Phase.BUILDING))
	var rows = terrain.park_rows(2)
	flow.state = Flow.BOSS
	terrain.park_all()
	var next: Node3D = terrain.park_ground(2).get_parent()
	for frame in 30:
		await process_frame
		world._process(0.0)
	t.check("the arena stops the next park", rows.get_child_count() == 0 and not next.can_process() and not world.contraptions.has(2))
	flow.state = Flow.VICTORY
	events.flow_changed.emit("victory")
	t.check("after the win the next park puts up its rows and machines", await _until(func() -> bool:
		world._process(0.0)
		return rows.is_ready() and world.contraptions.has(2)))
	t.check("it stays out of sight and out of the way", not next.visible and _parked(next))
	ctx.run.stage = ctx.stages.COUNT
	t.check("after the last win nothing is prepared", flow.run_ends_after(ctx.run.stage) and not flow.can_prepare_stage())
	_check_dressing_waits(flow, ctx)
	world.free()
	place.queue_free()
	await process_frame


# On the ride to a boss the scenery of the park behind the arena waits. It goes up in the win and behind the title.
func _check_dressing_waits(flow: Flow, ctx: Context) -> void:
	for ride: int in [Flow.GATES, Flow.LAUNCH]:
		flow.state = ride
		ctx.run.stage = 4
		t.check("on the ride to a boss the park behind it is not dressed", not flow.can_dress_ahead(5) and flow.can_prepare_stage())
		ctx.run.stage = 5
		t.check("on the ride to the next park of the same world it is", flow.can_dress_ahead(6))
	ctx.run.stage = 4
	flow.state = Flow.VICTORY
	t.check("in the win the park behind the boss is dressed", flow.can_dress_ahead(5))
	flow.state = Flow.TITLE
	t.check("behind the title it is dressed", flow.can_dress_ahead(5))


# Waits as long as it takes: on a slow machine the runner's own limit ends a wait that never comes true, and that is red.
# With `limit_ms` it gives up after that time and says no.
func _until(done: Callable, limit_ms := 0) -> bool:
	var began := Time.get_ticks_msec()
	while not done.call():
		if limit_ms > 0 and Time.get_ticks_msec() - began >= limit_ms:
			return false
		await process_frame
	return true


func _parked(root: Node) -> bool:
	var bodies := root.find_children("*", "CollisionObject3D", true, false)
	return not bodies.is_empty() and bodies.all(func(body): return body.collision_layer == 0 and body.collision_mask == 0)


func _ground_hit(parent: Node3D, at: Vector3) -> Node:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 20.0, at + Vector3.DOWN * 40.0, 1)
	return parent.get_world_3d().direct_space_state.intersect_ray(query).get("collider")


func _check_tick_builds(holder: Node3D) -> void:
	SimClock.ticks = true
	var ticked = Terrain.new(TABLE)
	var parent := Node3D.new()
	holder.add_child(parent)
	ticked.build(parent)
	var scatter = ticked.geometry_root(1).get_node_or_null("GroundScatter")
	t.check("ticks: stage 1's scatter is built at setup", scatter != null and scatter.is_ready())
	ticked.prepare(2)
	var ground = ticked.park_ground(2)
	# _roots, not geometry_root(): geometry_root() finishes a build still in progress.
	var root = ticked.geometry_root(2)
	t.check("ticks: parked tiles and scenery stay out of collision", _parked(root))
	var rows = root.get_node_or_null("ParkRows") if root != null else null
	var scatter2 = root.get_node_or_null("GroundScatter") if root != null else null
	t.check("ticks: prepare(2) builds stage 2's ground on the spot", ground != null and ground.is_ready())
	t.check("ticks: prepare(2) places stage 2's rows on the spot", rows != null and rows.is_ready(), str(rows))
	t.check("ticks: prepare(2) attaches stage 2's scatter on the spot", scatter2 != null and scatter2.is_ready())
	t.check("ticks: stage 2 is not built threaded, so its contraptions wait for the entry", not ticked.built_threaded(2))
	SimClock.ticks = false
	await process_frame
	parent.queue_free()


func _wait_ready(terrain, index: int) -> void:
	await _until(func() -> bool: return terrain.is_ready(index), BUILD_MS_MAX)


func _finish(holder: Node, events: Node, world: Node) -> void:
	for n in 3:
		await process_frame
	world.free()
	holder.queue_free()
	events.queue_free()
	await process_frame
	quit(t.verdict())
