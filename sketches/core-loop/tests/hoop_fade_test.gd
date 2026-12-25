extends SceneTree

# Checks HoopFade's lazy child DepthPre lifecycle:
#   - resting/whole hoop has zero _DepthPre nodes and keeps original opaque materials
#   - fading creates exactly one _DepthPre beside each view with identical global transform
#   - hiding the ring while fading hides the _DepthPre copy in tree
#   - returning whole frees every _DepthPre copy and restores the original materials
#   - planted fault: a detached _DepthPre left visible on a hidden ring is caught red

const T := preload("res://tests/support/t.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const ZIP_RING_MODEL := "res://assets/models/grapple/zip_shackle_ring.glb"

var _t := T.new("hoop_fade_test")


func _initialize() -> void:
	_run.call_deferred()


static func _depth_copies(ring: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in ring.find_children("*_DepthPre", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


static func _check_fading_state(ring: Node3D, view: MeshInstance3D) -> bool:
	var copies := _depth_copies(ring)
	return copies.size() == 1 and copies[0].get_parent() == view.get_parent() \
		and copies[0].global_transform.is_equal_approx(view.global_transform)


static func _check_hidden_state(copies: Array[MeshInstance3D]) -> bool:
	return copies.all(func(dp: MeshInstance3D) -> bool: return not dp.is_visible_in_tree())


func _run() -> void:
	HoopFade.reset_for_tests()
	var holder := Node3D.new()
	root.add_child(holder)
	var cam := Camera3D.new()
	cam.current = true
	holder.add_child(cam)
	cam.look_at_from_position(Vector3(4.9, 0.5, 2.9), Vector3(5.1, 0.2, -3.5), Vector3.UP)

	var ring := (load(ZIP_RING_MODEL) as PackedScene).instantiate() as Node3D
	ring.position = Vector3(0.0, 0.0, 0.0)
	ring.scale = Vector3.ONE * (5.5 / 3.9)
	holder.add_child(ring)
	var view := ring.find_child("ShackleRing", true, false) as MeshInstance3D
	var orig_0 := view.get_active_material(0)
	var orig_1 := view.get_active_material(1)
	HoopFade.attach(ring, 5.5)

	# 1. Resting/whole: no DepthPre nodes, original opaque materials intact.
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	cam.look_at_from_position(Vector3(0.0, 2.0, 24.0), Vector3.ZERO, Vector3.UP)
	await process_frame
	_t.eq("resting hoop has zero _DepthPre copies", _depth_copies(ring).size(), 0)
	_t.check("resting hoop keeps original opaque materials",
		view.get_active_material(0) == orig_0 and view.get_active_material(1) == orig_1)

	# 2. Fading: one _DepthPre beside view with identical global_transform.
	cam.look_at_from_position(Vector3(4.9, 0.5, 2.9), Vector3(5.1, 0.2, -3.5), Vector3.UP)
	HoopFade.set_ball(Vector3(5.1, 0.2, -3.5), 1.0)
	await process_frame
	var copies := _depth_copies(ring)
	_t.check("fading hoop spawns one _DepthPre beside view with matching global_transform",
		_check_fading_state(ring, view), "copies=%d" % copies.size())
	_t.check("fading hoop swaps surfaces off original opaque materials",
		view.get_active_material(0) != orig_0 and view.get_active_material(1) != orig_1)

	# 3. Ring hidden while fading: DepthPre is not visible in tree.
	ring.visible = false
	await process_frame
	_t.check("hiding a fading ring hides its _DepthPre in tree", _check_hidden_state(copies))
	ring.visible = true

	# Planted fault: detaching _DepthPre to holder leaves it visible even when ring is hidden.
	var rogue := MeshInstance3D.new()
	holder.add_child(rogue)
	ring.visible = false
	_t.check("planted: a detached _DepthPre stays visible when ring hides", not _check_hidden_state([rogue]))
	ring.visible = true
	rogue.queue_free()

	# 4. Whole again: DepthPre freed, original materials restored.
	HoopFade.set_ball(Vector3.ZERO, 0.0)
	cam.look_at_from_position(Vector3(0.0, 2.0, 24.0), Vector3.ZERO, Vector3.UP)
	await process_frame
	await process_frame
	_t.eq("whole hoop frees all _DepthPre copies", _depth_copies(ring).size(), 0)
	_t.check("whole hoop restores original opaque materials",
		view.get_active_material(0) == orig_0 and view.get_active_material(1) == orig_1)

	holder.queue_free()
	await process_frame
	HoopFade.reset_for_tests()
	quit(_t.verdict())
