extends SceneTree
# guards: src/world/contraptions.gd _step_glaze_job _start_glaze_sheen

# Rule (perf lane D): a Dig park stage built ahead on worker threads takes its park pass a step a
# frame (dig_scenery.gd ParkBuild) instead of all in its entry frame, and the result is the one the
# whole pass builds: the same batches, in the same order, at the same placements. The same holds
# for a park stage's contraptions built a device a frame (contraptions.gd begin/build_next/finish).
# Fixture: a one-stage table of park_sinkhole built whole (bot ticks); no check here is timed.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const LakeRows := preload("res://src/core/lake_rows.gd")
const Contraptions := preload("res://src/world/contraptions.gd")

const WAIT_MS := 20000
const TABLE := {"DEFS": [{"stage": 1, "world": 2, "map": "park_sinkhole"}]}

var t := T.new("dig_park_steps_test")


class QuietFlow extends RefCounted:
	var quiet := false

	func can_prepare_stage() -> bool:
		return quiet


class Ball extends Node3D:
	var shown := Vector3.ZERO

	func shown_position() -> Vector3:
		return shown


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	SimClock.ticks = true
	var terrain = Terrain.new(TABLE)
	terrain.build(holder)
	var map = terrain.map_for(1)
	var ground: Callable = terrain.ground_callable(1)
	t.check("a bot run's stage is not built threaded, so it keeps the entry build", not terrain.built_threaded(1))

	var whole_root := Node3D.new()
	holder.add_child(whole_root)
	var whole := DigScenery.build_park(whole_root, map, ground, 1)

	var stepped_root := Node3D.new()
	holder.add_child(stepped_root)
	var builder := DigScenery.new()
	var stepped: Node3D = builder._begin_park(stepped_root, map, ground, 1)
	var step := DigScenery.ParkBuild.new()
	step.builder = builder
	var flow := QuietFlow.new()
	step.flow = flow
	stepped.add_child(step)
	for n in 5:
		await process_frame
	t.check("the stepped pass waits while the stage is not calm", builder._phase == 0 and builder._batches.is_empty()
		and stepped.find_children("*", "MultiMeshInstance3D", true, false).is_empty())
	flow.quiet = true
	var frames := 0
	# A worker does its part in real time, so the wait is in seconds: a fast computer draws thousands of frames meanwhile.
	# The pass ends within half a second here; WAIT_MS leaves room for a busy one.
	var until := Time.get_ticks_msec() + WAIT_MS
	while is_instance_valid(step) and not step.is_queued_for_deletion() and Time.get_ticks_msec() < until:
		await process_frame
		frames += 1
	t.check("the stepped pass takes more than one frame and ends", frames > 1 and (not is_instance_valid(step) or step.is_queued_for_deletion()), "%d frames" % frames)
	var a := _views(whole)
	var b := _views(stepped)
	t.check("the stepped pass builds the same batches in the same order", a.keys() == b.keys(), "%d vs %d batches" % [a.size(), b.size()])
	var same := a.keys() == b.keys()
	for key in a.keys():
		same = same and b.has(key) and a[key] == b[key]
	t.check("every stepped batch has the whole pass's placements", same and not a.is_empty())
	t.check("the stepped pass has the effects node", stepped.get_node_or_null("DigFx") != null)
	t.check("the stepped pass marks the whole pass's cut faces", whole.get_node("DigFx").faces == stepped.get_node("DigFx").faces)

	# The lake outlives the pass that built it and still knows its ground: a ball that rolls there leaves a wake.
	step = null
	builder = null
	await process_frame
	var lake := stepped.get_node("StillLake")
	var ball := Ball.new()
	holder.add_child(ball)
	lake.bind(ball)
	for n in 30:
		ball.shown = Vector3(-20.0 + n * 0.3, float(LakeRows.of("park_sinkhole")["level"]) + 0.9, 160.0)
		lake._process(1.0 / 60.0)
	t.check("a ball in the lake leaves a wake once the builder is gone", lake.get_node("Water").material_override.get_shader_parameter("way_count") > 2)

	# Entry finishes a pass still running: a few steps, then ParkBuild.finish().
	var cut_root := Node3D.new()
	holder.add_child(cut_root)
	var cut_builder := DigScenery.new()
	var cut: Node3D = cut_builder._begin_park(cut_root, map, ground, 1)
	var cut_step := DigScenery.ParkBuild.new()
	cut_step.builder = cut_builder
	cut.add_child(cut_step)
	for n in 5:
		await process_frame
	cut_step.finish()
	t.check("entry's finish of a running pass builds the whole pass's batches", _views(cut) == a)

	var once := Contraptions.new()
	holder.add_child(once)
	once.setup(map, ground, 14.0, 26.0)
	var piece := Contraptions.new()
	holder.add_child(piece)
	piece.begin(map, ground, 14.0, 26.0)
	# A long device (a water tube, a glaze) may take several calls, but no call finishes two.
	var built := []
	piece.item_built.connect(func(kind: String, _item: Dictionary): built.append(kind))
	var calls := 0
	var most := 0
	while piece.unbuilt():
		var before := built.size()
		piece.build_next()
		most = maxi(most, built.size() - before)
		calls += 1
	piece.finish()
	var expected: Array = map.contraptions.map(func(spec): return spec.kind)
	t.check("contraptions finish at most one device a call, in the park's order", most == 1 and built == expected and calls > 1,
		"%d calls, %d at once, built %s, expected %s" % [calls, most, built, expected])
	t.check("contraptions built a device a call match setup's", _devices(once) == _devices(piece), "%s vs %s" % [_devices(once), _devices(piece)])
	t.check("contraptions built a device a call have setup's nodes where setup put them", _nodes(once) == _nodes(piece), "%d vs %d nodes" % [_nodes(once).size(), _nodes(piece).size()])

	SimClock.ticks = false
	holder.queue_free()
	await process_frame
	quit(t.verdict())


func _views(scenery: Node) -> Dictionary:
	var out := {}
	for view in scenery.find_children("*", "MultiMeshInstance3D", true, false):
		out[String(view.name)] = view.get_meta("origins", PackedVector3Array())
	return out


func _devices(c) -> Array:
	return [c.barges.size(), c.lifts.size(), c.launchers.size(), c.cables.size(), c.valves.size(), c.walls.size(),
		c.thermals.size(), c.cinders.size(), c.glazes.size()]


# Every node under a Contraptions as its class and place; unnamed nodes take engine names that differ per build.
func _nodes(c: Node) -> Array:
	return c.find_children("*", "", true, false).map(func(n): return [n.get_class(), n.global_transform if n is Node3D else null])
