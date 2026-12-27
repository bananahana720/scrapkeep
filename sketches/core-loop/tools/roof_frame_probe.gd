extends SceneTree

# Times, on the main thread, what the Sinkhole's cave roof and scenery cost the frame a park built ahead is ready,
# and every frame after it in which they go on. One line a piece, then the longest. Run it headless.

const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const EventGround := preload("res://src/world/events/event_ground.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")

const TABLE := {"DEFS": [{"stage": 1, "world": 2, "map": "park_sinkhole"}]}
const MAP := "park_sinkhole"

var _longest := 0.0
var _where := ""


class Calm extends RefCounted:
	func can_prepare_stage() -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.make_current()
	var terrain = Terrain.new(TABLE)
	terrain.build(holder)
	var map = terrain.map_for(1)
	var ground: Callable = terrain.ground_callable(1)
	var baked = terrain.park_ground(1)
	var row: Dictionary = map.park.event_rows.filter(func(r): return r.kind == "cave_in")[0]
	var site: Dictionary = map.park.park_rows.filter(func(r): return r.id == row.site)[0]
	var look := ParkTerrain.loose_ground_material(MAP)
	await process_frame

	if "--covered" in OS.get_cmdline_user_args():
		await _covered(holder, map, ground, baked, site, look, float(row.effect.depth_m))
		return
	var stage_root := Node3D.new()
	stage_root.visible = false
	holder.add_child(stage_root)
	var started := Time.get_ticks_usec()
	EventGround.cave_roof(baked.heights, baked.holes, site, stage_root, look, float(row.effect.depth_m))
	DigScenery.build_ahead(stage_root, map, ground, 1, Calm.new())
	_note("park ready", started)

	# Every node that goes on by itself is driven by hand, one frame each, so that only its own work is timed.
	var frame := 0
	while true:
		var going := stage_root.find_children("*", "Node", true, false).filter(
				func(n): return n.get_script() != null and n.has_method("_process") and n.has_method("finish") and not n.is_queued_for_deletion())
		if going.is_empty():
			break
		for node: Node in going:
			node.set_process(false)
			# Which part of the scenery's pass this is, where the node is its stepper.
			var builder = node.get("builder")
			var part := "" if builder == null or not builder.has_method("part") else " phase %d" % builder.part()
			started = Time.get_ticks_usec()
			node._process(0.016)
			_note("%s frame %d%s" % [node.name, frame, part], started)
		frame += 1
		await process_frame
	print("roof_frame_probe: longest %.1f ms (%s), %d later frames" % [_longest, _where, frame])
	print("roof_frame_probe: built %s" % _count(stage_root))
	quit()


# The worst the frame under the cover can be: the stage is entered the frame after its park was ready, so all of it
# is done at once.
func _covered(holder: Node3D, map, ground: Callable, baked, site: Dictionary, look: Material, depth_m: float) -> void:
	var stage_root := Node3D.new()
	stage_root.visible = false
	holder.add_child(stage_root)
	EventGround.cave_roof(baked.heights, baked.holes, site, stage_root, look, depth_m)
	var scenery := DigScenery.build_ahead(stage_root, map, ground, 1, Calm.new())
	var step := scenery.get_node("ParkBuild")
	step.set_process(false)
	await process_frame
	var started := Time.get_ticks_usec()
	stage_root.visible = true
	step.finish()
	print("roof_frame_probe: covered frame %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	print("roof_frame_probe: built %s" % _count(stage_root))
	quit()


# What stands there, to be the same before and after: the counts, and one number each for what is drawn and for
# what a ball meets, whatever order it was built in.
func _count(stage_root: Node) -> String:
	var bodies := stage_root.find_children("*", "PhysicsBody3D", true, false)
	var shapes := stage_root.find_children("*", "CollisionShape3D", true, false)
	var meshes := stage_root.find_children("*", "MeshInstance3D", true, false)
	var batches := stage_root.find_children("*", "MultiMeshInstance3D", true, false)
	var drawn: Array[int] = []
	var vertices := 0
	for view: MeshInstance3D in meshes:
		var arrays := []
		var mesh := view.mesh
		for surface in (mesh.get_surface_count() if mesh is ArrayMesh else 0):
			var data: Array = mesh.surface_get_arrays(surface)
			vertices += (data[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			arrays.append(data)
		drawn.append(hash([view.global_transform, arrays]))
	var placed := 0
	for batch: MultiMeshInstance3D in batches:
		var many := batch.multimesh
		if many == null:
			continue
		placed += many.instance_count
		var where := []
		for n in many.instance_count:
			where.append(many.get_instance_transform(n))
		drawn.append(hash([batch.global_transform, where]))
	var met: Array[int] = []
	for node: CollisionShape3D in shapes:
		var shape := node.shape
		var data: Variant = null
		if shape is ConcavePolygonShape3D:
			data = shape.get_faces()
		elif shape is ConvexPolygonShape3D:
			data = shape.points
		elif shape is BoxShape3D:
			data = shape.size
		elif shape is CylinderShape3D or shape is CapsuleShape3D:
			data = [shape.radius, shape.height]
		elif shape is SphereShape3D:
			data = shape.radius
		met.append(hash([node.global_transform, node.disabled, data]))
	drawn.sort()
	met.sort()
	return "%d bodies, %d shapes (%d), %d meshes and %d batches of %d (%d, %d vertices)" % [bodies.size(),
			shapes.size(), hash(met), meshes.size(), batches.size(), placed, hash(drawn), vertices]

func _note(what: String, started: int) -> void:
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	if ms > _longest:
		_longest = ms
		_where = what
	if ms > 1.0:
		print("  %6.1f ms  %s" % [ms, what])
