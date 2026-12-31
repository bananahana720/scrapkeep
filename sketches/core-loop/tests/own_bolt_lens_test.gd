extends SceneTree
# guards: src/combat/effects.gd _process _draw_bolt _across bolt

# The ball's own thick lightning, passing the camera: it fades away towards the lens and is nowhere wider in the
# picture than a thirtieth of it. Far off it keeps its full width.

const T := preload("res://tests/support/t.gd")
const Effects := preload("res://src/combat/effects.gd")
const Strokes := preload("res://src/combat/effect_strokes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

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
	await _pieces_join()
	await _bolt_lives()
	await _bolt_is_mild()
	_lightning_clears_the_lens()
	_short_arc_is_slim()
	quit(_t.verdict())


func _fresh() -> Effects:
	var effects := Effects.new()
	root.add_child(effects)
	effects.setup()
	await process_frame
	return effects


# Every piece of a thick line begins at the two corners where the one before it ended, and a closed ring's first piece
# at those of its last.
func _pieces_join() -> void:
	var effects := await _fresh()
	var sides := 8
	var points := PackedVector3Array()
	for i in sides + 1:
		var _full := points.append(Vector3(0.0, -2.0, -12.0) + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides) * 3.0)
	effects.ribbon(points, Color.WHITE, WIDTH)
	await process_frame
	var view: MeshInstance3D = effects.get_child(0)
	var mesh: ImmediateMesh = view.mesh
	var corners: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# A piece is two strips of six corners, the sheath and then its core.
	var whole := _t.eq("a closed ring draws all its pieces", corners.size(), sides * 12)
	if not whole:
		return
	var gap := 0.0
	var seam := 0.0
	for piece in sides:
		for strip: int in [0, 6]:
			var ends := piece * 12 + strip
			var begins := (piece + 1) % sides * 12 + strip
			var apart := maxf(corners[ends + 5].distance_to(corners[begins]), corners[ends + 2].distance_to(corners[begins + 1]))
			if piece == sides - 1:
				seam = maxf(seam, apart)
			else:
				gap = maxf(gap, apart)
	var _joined := _t.check("neighbouring pieces share their corners", gap < 0.001, "%.4f m apart" % gap)
	var _closed := _t.check("a closed ring has no gap at its seam", seam < 0.001, "%.4f m apart" % seam)


# A thick bolt is a lightning stroke that outlives a thin arc.
func _bolt_lives() -> void:
	var effects := await _fresh()
	var arcs: MultiMeshInstance3D = effects.get_node("Strokes/Strokes%d" % Strokes.Kind.ARC)
	effects.bolt(Vector3(-1.0, 0.0, -8.0), Vector3(1.0, 0.0, -8.0), Color.WHITE, WIDTH)
	effects._process(0.0)
	var _drawn := _t.eq("a thick bolt is drawn as one arc stroke", arcs.multimesh.visible_instance_count, 1)
	effects._process(Effects.BOLT_LIFE - 0.05)
	var _stays := _t.eq("it is still there just before its own life ends", arcs.multimesh.visible_instance_count, 1)
	effects._process(0.1)
	var _gone := _t.eq("and gone just after", arcs.multimesh.visible_instance_count, 0)


# One step of a rocket's trail is a line, not a blot; a long arc keeps its full width.
func _short_arc_is_slim() -> void:
	var step := Effects.arc_width(Vector3.ZERO, Vector3(0.4, 0.0, 0.0))
	var _slim := _t.check("a short arc is no wider than its share of its length", step > 0.0 and step <= 0.4 * Effects.ARC_SLIM + 0.0001, "%.3f m" % step)
	var _wide := _t.near("a long arc keeps its full width", Effects.arc_width(Vector3.ZERO, Vector3(10.0, 0.0, 0.0)), Effects.ARC_WIDTH, 0.001)


# With flashes reduced, a bolt half spent is no brighter than a thick line half spent.
func _bolt_is_mild() -> void:
	var effects := await _fresh()
	var line := await _fresh()
	var before := FlashGuard.on
	FlashGuard.on = true
	effects.bolt(Vector3(-1.0, 0.0, -8.0), Vector3(1.0, 0.0, -8.0), Color.WHITE, WIDTH)
	line.ribbon(PackedVector3Array([Vector3(-1.0, 0.0, -8.0), Vector3(1.0, 0.0, -8.0)]), Color.WHITE, WIDTH)
	effects._process(Effects.BOLT_LIFE * 0.5)
	line._process(Effects.BOLT_LIFE * 0.5)
	var shines := effects.brightest()
	var allowed := line.brightest()
	FlashGuard.on = before
	var _mild := _t.check("with flashes reduced a bolt is no brighter than a thick line", shines > 0.0 and shines <= allowed + 0.001, "%.3f, line %.3f" % [shines, allowed])


# Headless draws no shader, so its text is read: lightning fades where the thick lines do.
func _lightning_clears_the_lens() -> void:
	var code := Strokes.SHADER.code
	var _same := _t.check("lightning fades at the lens where thick lines do",
		code.contains("const vec2 LENS = vec2(%.1f, %.1f);" % [Effects.LENS_GONE_M, Effects.LENS_WHOLE_M]))
	var fades := RegEx.create_from_string("clear = kind == KIND_ARC \\? smoothstep\\(LENS\\.x, LENS\\.y,[\\s\\S]*ALPHA = [^;]*\\bclear\\b")
	var _used := _t.check("and that fade is in what is drawn", fades.search(code) != null)
