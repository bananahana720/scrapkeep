extends SceneTree

# The road and the loose rock round the hoist's ramps lead into both feet, lie on the ground and are nothing a ball
# could hit.

const Look := preload("res://src/combat/pit_hoist_look.gd")
const Spill := preload("res://src/combat/pit_spill.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const T := preload("res://tests/support/t.gd")

# A ball stands 0.95 m over its foot. What is thrown up higher than this would hide its lower half.
const HIGHEST := 0.4

var checks := T.new("pit_spill_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bearings: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT]
	var parts := Spill.lay(bearings, _edge, _ground, Look.new())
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
	holder.queue_free()
	await process_frame
	quit(checks.verdict())


# Sloping ground, so a part laid at a fixed height shows.
func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, 0.05 * at.x - 0.03 * at.z, at.z)


func _edge(out: Vector3, parts: int) -> Array:
	var side := out.cross(Vector3.UP)
	return range(parts + 1).map(func(k: int) -> Array: return [out * Rig.FOOT + side * lerpf(-Rig.MOUTH, Rig.MOUTH, float(k) / parts), out])
