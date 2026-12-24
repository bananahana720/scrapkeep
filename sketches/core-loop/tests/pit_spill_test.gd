extends SceneTree

# The road and the loose rock round the hoist's ramps lead into both feet, lie on the ground and are nothing a ball
# could hit.

const Look := preload("res://src/combat/pit_hoist_look.gd")
const Spill := preload("res://src/combat/pit_spill.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const T := preload("res://tests/support/t.gd")

# A ball stands 0.95 m over its foot. What is thrown up higher than this would hide its lower half.
const HIGHEST := 0.4

# So many points of the ground may be asked for between two pictures. One costs about 5 microseconds.
const MOST_AT_ONCE := 260
# The road is laid in at least so many pieces.
const LEAST_WAITS := 30

var checks := T.new("pit_spill_test")
var _asked := {}
var _after := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bearings: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT]
	var parts: Array[GeometryInstance3D] = await Spill.lay(bearings, _edge, _ground, Look.new(), process_frame)
	checks.check("no picture waits for more than a small piece of the work (%d of %d points)" % [_most(), _all()], _most() <= MOST_AT_ONCE and _all() > MOST_AT_ONCE * 10)
	# Gone at every one of its waits, so that none forgets to look, until the road is done before the hoist goes.
	var waits := 0
	_after = 0
	while _after == 0 and waits < 200:
		var gone := Node3D.new()
		gone.set_script(_script_of("extends Node3D\nfunc ground(at: Vector3) -> Vector3:\n\treturn at"))
		_after = -1
		_dropped(bearings, gone)
		for i in waits:
			await process_frame
		gone.free()
		for i in 2:
			await process_frame
		waits += 1
	checks.check("a hoist that goes away takes its unfinished road with it, at each of its waits", waits > LEAST_WAITS and _after == 4, "%d waits, then %d parts" % [waits - 1, _after])
	checks.check("it is one mesh and three heaps of stones", parts.size() == 4, str(parts.size()))
	var holder := Node3D.new()
	root.add_child(holder)
	for part in parts:
		holder.add_child(part)
	checks.check("nothing in it can stop a ball", holder.find_children("*", "CollisionObject3D", true, false).is_empty()
		and holder.find_children("*", "CollisionShape3D", true, false).is_empty())
	checks.check("nothing in it runs", parts.all(func(part): return part.get_script() == null))
	var worst := Vector2(INF, -INF)
	for at: Vector3 in (parts[0] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var over := at.y - _ground(at).y
		worst = Vector2(minf(worst.x, over), maxf(worst.y, over))
	checks.check("the dust lies on the ground, never in it and never high (%.2f to %.2f m)" % [worst.x, worst.y], worst.x > 0.0 and worst.y < HIGHEST)
	var low := INF
	for part in parts.slice(1):
		var many: MultiMesh = (part as MultiMeshInstance3D).multimesh
		for k in many.instance_count:
			var at := many.get_instance_transform(k).origin
			low = minf(low, -absf(at.y - _ground(at).y))
	checks.check("every stone lies on the ground (%.2f m off)" % -low, low > -0.01)
	for i in bearings.size():
		var out := bearings[i]
		var end := Spill.way_at(out, bearings[1 - i], 1.0)
		var last := (end - Spill.way_at(out, bearings[1 - i], 0.95)).normalized()
		checks.check("road %d ends in the ramp's mouth and points up it" % i, end.dot(out) < Rig.FOOT and end.dot(out) > Rig.CREST
			and absf(end.dot(bearings[1 - i])) < Rig.MOUTH * 0.5 and last.dot(-out) > 0.95)
	var right := _facing(Look.stone(0, Look.PLATE), Look.PLATE)
	var wrong := _facing(Look.stone(0), Look.PLATE)
	checks.check("a stone pressed to a plate is lit and painted from the side it faces", right > 0.8 and wrong < 0.6, "%.2f, and %.2f for one that is not corrected" % [right, wrong])
	holder.queue_free()
	await process_frame
	quit(checks.verdict())


# Sloping ground, so a part laid at a fixed height shows.
func _ground(at: Vector3) -> Vector3:
	_asked[Engine.get_process_frames()] = _asked.get(Engine.get_process_frames(), 0) + 1
	return Vector3(at.x, 0.05 * at.x - 0.03 * at.z, at.z)


func _edge(out: Vector3, parts: int) -> Array:
	var side := out.cross(Vector3.UP)
	return range(parts + 1).map(func(k: int) -> Array: return [out * Rig.FOOT + side * lerpf(-Rig.MOUTH, Rig.MOUTH, float(k) / parts), out])


# How well the normals that a MultiMesh makes of this stone, pressed to `flat`, agree with its sides, by area. 1 is all.
func _facing(mesh: Mesh, flat: float) -> float:
	var press := Vector3(1.0, flat, 1.0)
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var agree := 0.0
	var whole := 0.0
	for k in range(0, order.size(), 3):
		var side := ((points[order[k + 2]] - points[order[k]]) * press).cross((points[order[k + 1]] - points[order[k]]) * press)
		whole += side.length()
		for n in 3:
			agree += side.dot((normals[order[k + n]] * press).normalized()) / 3.0
	return agree / whole


func _most() -> int:
	return _asked.values().max()


func _all() -> int:
	return _asked.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)


func _dropped(bearings: Array[Vector3], owner: Node3D) -> void:
	var parts: Array[GeometryInstance3D] = await Spill.lay(bearings, _edge, Callable(owner, "ground"), Look.new(), process_frame)
	_after = parts.size()
	for part in parts:
		part.free()


func _script_of(source: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script
