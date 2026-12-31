extends SceneTree
# guards: src/combat/effects.gd _process _draw_bolt

# The ball's own thick lightning, passing the camera: it fades away towards the lens and is nowhere wider in the
# picture than a thirtieth of it. Far off it keeps its full width.

const T := preload("res://tests/support/t.gd")
const Effects := preload("res://src/combat/effects.gd")
const Strokes := preload("res://src/combat/effect_strokes.gd")

const WIDTH := 0.5

var _t := T.new("own_bolt_lens_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	await process_frame
	# From behind the lens, past it close by, and on to far off.
	effects.ribbon(PackedVector3Array([Vector3(0.2, -0.4, 1.0), Vector3(0.4, -0.3, -2.0), Vector3(1.0, 0.0, -9.0),
		Vector3(2.0, 1.0, -60.0)]), Color.WHITE, WIDTH)
	await process_frame
	var mesh: ImmediateMesh = effects.get_child(0).mesh
	var mat: StandardMaterial3D = mesh.surface_get_material(0)
	_t.check("thick lines fade out towards the lens", mat.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		and mat.distance_fade_min_distance >= 3.0 and mat.distance_fade_max_distance > mat.distance_fade_min_distance)
	var corners: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var frame := root.get_visible_rect().size
	var half_picture_per_metre := tan(deg_to_rad(lens.fov) * 0.5) * frame.x / frame.y
	var widest := 0.0
	var nearest := INF
	var far := 0.0
	for i in range(0, corners.size(), 6):
		for end in [[corners[i], corners[i + 1]], [corners[i + 5], corners[i + 2]]]:
			var deep: float = -(end[0] + end[1]).z * 0.5
			var width: float = end[0].distance_to(end[1])
			nearest = minf(nearest, deep)
			widest = maxf(widest, width / (2.0 * deep * half_picture_per_metre))
			if deep > 50.0:
				far = maxf(far, width)
	_t.check("something of the line is drawn", corners.size() >= 12, str(corners.size()))
	_t.check("nowhere wider than a thirtieth of the picture", widest <= 1.0 / 30.0 + 0.0005, "%.4f" % widest)
	_t.check("cut off before it reaches the lens", nearest >= 1.4, "%.2f m" % nearest)
	_t.check("its full width far off", is_equal_approx(far, WIDTH), "%.3f m" % far)
	# The ball strikes something behind the camera: nothing of the thick line is left to draw, and the thin lines of
	# the same frame still are.
	var behind := Effects.new()
	root.add_child(behind)
	behind.setup()
	await process_frame
	behind.ribbon(PackedVector3Array([Vector3(0.0, 0.0, 2.0), Vector3(0.5, 0.0, 5.0), Vector3(0.0, 0.5, 9.0)]), Color.WHITE, WIDTH)
	behind.arc(Vector3(-1.0, 0.0, -8.0), Vector3(1.0, 0.0, -8.0), Color.WHITE)
	await process_frame
	var drawn: ImmediateMesh = behind.get_child(0).mesh
	# Nothing of the thick line is drawn, so its surface was never opened; the arc stands in the batch of the short strokes.
	var arcs: MultiMeshInstance3D = behind.get_node("Strokes/Strokes%d" % Strokes.Kind.ARC)
	_t.check("a line wholly behind the lens leaves the arc drawn", drawn.get_surface_count() == 0
		and arcs.multimesh.visible_instance_count == 1 and arcs.is_visible_in_tree() and arcs.material_override is ShaderMaterial,
		"%d surfaces, %d arcs" % [drawn.get_surface_count(), arcs.multimesh.visible_instance_count])
	# More at once than the batch has room for: it draws what fits.
	for i in Strokes.ROOM[Strokes.Kind.ARC] + 50:
		behind.arc(Vector3(-1.0, 0.0, -8.0), Vector3(1.0, 0.0, -8.0), Color.WHITE)
	await process_frame
	var _fits := _t.eq("a crowd of arcs fills its batch and no more", arcs.multimesh.visible_instance_count, Strokes.ROOM[Strokes.Kind.ARC])
	quit(_t.verdict())
