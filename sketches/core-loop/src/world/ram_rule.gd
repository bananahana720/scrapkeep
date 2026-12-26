extends Object

# What a box or a cracked wall asks of the ball that rams it, and how it says no.
# The bar is a share of the cruise that every pilot reaches from a stand within about five metres, and that a ram from
# the side still counts for.
const PER_CRUISE := 0.65
# A box with a risk inside opens for a ram that is meant: faster, at its face, with the stick held at it or in a sprint.
const RISK_PER_CRUISE := 0.85
const FACE_ON := 0.7

# A refused ram knocks and shows for a moment where to hit. Slower than this share of the cruise it was no ram.
const TRY_PER_CRUISE := 0.25
const GAP_S := 3.0
const CONTACT_M := 1.2
const MARK_S := 1.4
# The strokes rush in once, from this many times as far out, faster and faster: standing still they read as the blow
# coming back.
const MARK_FROM := 2.0
const MARK_RUSH_S := 0.4
const MARK_OFF_M := 0.3
const MARK_LOW_M := 1.3
const MARK_INNER_M := 1.5
const MARK_OUTER_M := 2.5
const MARK_HALF_W_M := 0.42
const RIM_M := 0.12
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const SAID := "ram_refused_tick"


static func bar(cruise: float) -> float:
	return cruise * PER_CRUISE


static func risk_bar(cruise: float) -> float:
	return cruise * RISK_PER_CRUISE


# `out` points straight away from the face, `wish` is where the stick sends the ball.
static func meant(velocity: Vector3, wish: Vector3, out: Vector3, sprinting: bool) -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return -flat.dot(out) >= flat.length() * FACE_ON and (sprinting or -wish.dot(out) >= FACE_ON)


# `face`: a place on the front, its z straight out, its y up. `toward`: the ball's speed into it.
static func refuse(ctx, host: Node3D, face: Transform3D, toward: float, shows := true) -> void:
	if toward < ctx.tuning.f("cruise") * TRY_PER_CRUISE:
		return
	var tick := Engine.get_physics_frames()
	if tick - int(host.get_meta(SAID, -1000000)) < int(GAP_S * Engine.physics_ticks_per_second):
		return
	host.set_meta(SAID, tick)
	ctx.events.verb_failed.emit("roll", "under_bar", ctx.player.ball_position())
	if not shows:
		return
	var mark := MeshInstance3D.new()
	mark.name = "RamMark"
	mark.mesh = _strokes()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := GuideMarks.make_world_pbr_material(int(ctx.run.world), Palette.LEDGER_CREAM, 0.0, 1.0)
	# Worn paint: the scanned roughness and grain, not the iron's own brown.
	paint.albedo_texture = null
	# Fronts often stand in the shade, where lit cream turns grey.
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	mark.material_override = paint
	host.add_child(mark)
	mark.global_transform = face.translated_local(Vector3(0.0, 0.0, MARK_OFF_M))
	if not MotionPrefs.reduced_motion and (ctx.camera == null or not ctx.camera.reduced_motion):
		var last := mark.scale
		mark.scale = last * Vector3(MARK_FROM, MARK_FROM, 1.0)
		mark.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(mark, "scale", last, MARK_RUSH_S) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var fade := mark.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fade.tween_property(paint, "albedo_color:a", 0.0, MARK_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade.tween_callback(mark.queue_free)


# Five strokes that point at the place to hit, round the ball that stands before it.
static func _strokes() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[Palette.CHARCOAL, RIM_M, 0.0], [Color.WHITE, 0.0, 0.02]]:
		st.set_color(layer[0])
		var rim: float = layer[1]
		for k in 5:
			var out := Vector3.RIGHT.rotated(Vector3.BACK, PI * k / 4.0)
			var side := Vector3(-out.y, out.x, 0.0) * (MARK_HALF_W_M + rim)
			var lift := Vector3(0.0, 0.0, layer[2])
			st.add_vertex(out * (MARK_INNER_M - rim * 2.0) + lift)
			st.add_vertex(out * (MARK_OUTER_M + rim) + side + lift)
			st.add_vertex(out * (MARK_OUTER_M + rim) - side + lift)
	st.generate_normals()
	return st.commit()
