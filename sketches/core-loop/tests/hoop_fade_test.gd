extends SceneTree

# Checks HoopFade's lazy child DepthPre lifecycle:
#   - resting/whole hoop has zero _DepthPre nodes and keeps original opaque materials
#   - fading creates exactly one _DepthPre beside each view with identical global transform
#   - hiding the ring while fading hides the _DepthPre copy in tree
#   - returning whole frees every _DepthPre copy and restores the original materials
#   - planted fault: a detached _DepthPre left visible on a hidden ring is caught red
#   - a mast fades as one piece in its own paint: at the lens, and where it stands before the ball
# PLANT --plant-depth-first -> [a mast before the ball thins as one piece: the ball's glass comes first, then its depth, then its colour]
# PLANT --plant-post-left-out -> [a mast before the ball thins as one piece]

const T := preload("res://tests/support/t.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const MAST_MODEL := "res://assets/models/grapple/zip_anchor_mast.glb"
const IRON := "res://assets/materials/highdraft/iron_mast.tres"
const IRON_THIN := preload("res://assets/materials/highdraft/iron_mast_fade.gdshader")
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

	ring.free()
	await _check_mast(holder, cam)

	holder.queue_free()
	await process_frame
	HoopFade.reset_for_tests()
	quit(_t.verdict())


func _check_mast(holder: Node3D, cam: Camera3D) -> void:
	var mast := (load(MAST_MODEL) as PackedScene).instantiate() as Node3D
	mast.scale = Vector3(1.5, 2.0, 1.5)
	holder.add_child(mast)
	var view := mast.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var iron: Material = load(IRON)
	for i in view.mesh.get_surface_count():
		view.set_surface_override_material(i, iron)
	var shader := (iron as ShaderMaterial).shader
	var paint := FileAccess.get_file_as_string("res://assets/materials/highdraft/iron_mast.gdshaderinc")
	_t.check("the mast's paint cuts no dots into itself", paint.contains("void fragment") and not paint.contains("discard") and not paint.contains("chase_"))
	if not T.plant_active("--plant-post-left-out"):
		HoopFade.attach_post(mast, 1.2, 10.0)
	# [what stands where, the lens, the ball, the least and the most of it that is seen]
	var rows := [
		["a mast far from the way is whole", Vector3(30, 8, 12), Vector3(30, 6, 0), 1.0, 1.0],
		["a mast before the ball thins as one piece", Vector3(0, 9, 12), Vector3(0, 7, -8), 0.24, 0.26],
		["a mast beside the line to the ball thins less", Vector3(2.6, 9, 12), Vector3(2.6, 7, -8), 0.5, 0.95],
		["a mast behind the ball is whole", Vector3(0, 9, 20), Vector3(0, 7, 3), 1.0, 1.0],
		["a mast at the lens is gone", Vector3(1.9, 9, 0), Vector3(9, 7, 0), 0.0, 0.01],
		["over the mast's top the ball is seen past it", Vector3(0, 33, 9), Vector3(0, 28, -4), 1.0, 1.0],
		["a mast left behind is whole again", Vector3(30, 8, 12), Vector3(30, 6, 0), 1.0, 1.0],
	]
	for row: Array in rows:
		cam.look_at_from_position(row[1], row[2], Vector3.UP)
		HoopFade.set_ball(row[2], 0.9)
		await process_frame
		await process_frame
		var seen := _seen(view)
		_t.check(row[0], seen >= row[3] - 0.001 and seen <= row[4] + 0.001, "%.2f seen" % seen)
		var whole := is_equal_approx(seen, 1.0)
		_t.eq("%s: a depth copy only while it is thinned" % row[0], _depth_copies(mast).size(), 0 if whole else 1)
		var worn := view.get_active_material(0) as ShaderMaterial
		_t.check("%s: it keeps the look of its own paint" % row[0], worn == iron if whole else worn.shader == IRON_THIN
				and shader.get_shader_uniform_list().all(func(field: Dictionary) -> bool: return worn.get_shader_parameter(field.name) == iron.get_shader_parameter(field.name)))
		if not whole:
			var copy := _depth_copies(mast)[0]
			if T.plant_active("--plant-depth-first"):
				copy.material_override = copy.material_override.duplicate()
				copy.material_override.render_priority = -1
			_t.check("%s: the ball's glass comes first, then its depth, then its colour" % row[0], 0 < copy.material_override.render_priority
					and copy.material_override.render_priority < worn.render_priority)
	# No step from picture to picture as the ball rolls past behind it.
	var last := -1.0
	var jump := 0.0
	for k in 121:
		var x := -6.0 + 0.1 * k
		HoopFade.set_ball(Vector3(x, 7, -8), 0.9)
		cam.look_at_from_position(Vector3(x, 9, 12), Vector3(x, 7, -8), Vector3.UP)
		await process_frame
		var seen := _seen(view)
		jump = maxf(jump, absf(seen - last)) if last >= 0.0 else 0.0
		last = seen
	_t.check("it thins without a jump", jump < 0.1, "%.3f" % jump)
	mast.free()


static func _seen(view: MeshInstance3D) -> float:
	var alpha: Variant = view.get_instance_shader_parameter("hoop_alpha")
	return alpha if alpha != null else 1.0
