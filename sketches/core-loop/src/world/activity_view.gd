extends Node3D

const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const PresentationRows := preload("res://src/presentation/rows.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")


const FlashGuard := preload("res://src/core/flash_guard.gd")
const COLUMN_HEIGHT := 6.0
const COLUMN_WIDTH := 1.4
const GLYPH_SIZE := 3.2
const GEM_UP_M := 1.4
const GLYPH_ENERGY := 2.4
const COLUMN_ENERGY := 1.8
const COLUMN_FADE := Vector2(3.0, 14.0)
const BEAM_ALPHA := 0.5
const RING_DASHES := 20
const RING_VIEW_END_M := 420.0
const RING_VIEW_MARGIN_M := 30.0
const WORD_REACH := 30.0
const WORD_RELEASE_M := 4.0
const WORD_HEIGHT := 5.0
const WORD_CLEARANCE_M := 1.7
const WORD_GAP := 116.0
const WORD_OUTLINE := 14
const WORD_WIDTH := 760.0

var id := ""
var column: MeshInstance3D
var glyph: Node3D
var ring: Ring
var word: Label3D
var shown := true
var cue_record := {}
var _tell_audio
var word_reach := WORD_REACH
var _signal: SalvageSignal
var _tell_heard := false

static var _shared := {}


func build(activity_id: String, ring_radius: float, tell := {}, tell_audio = null) -> void:
	id = activity_id
	name = "View_" + id
	var row := EventKinds.activity_row(String(tell.get("record", id))).duplicate(true)
	if not tell.is_empty():
		row["word"] = tell.word
	cue_record = row
	_tell_audio = tell_audio
	var color := EventKinds.role_color(String(row.color))
	column = MeshInstance3D.new()
	column.name = "Column"
	column.mesh = PropMeshes.cached_mesh("signal_mast", _mast)
	column.material_override = _column_material(color)
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	column.position = Vector3.UP * COLUMN_HEIGHT * 0.5
	add_child(column)
	column.add_child(_flare(color))
	glyph = _glyph(String(row.get("shape", "none")), color)
	glyph.name = "Glyph"
	glyph.position = Vector3.UP * (COLUMN_HEIGHT + GLYPH_SIZE)
	add_child(glyph)
	ring = make_ring(ring_radius, color)
	ring.name = "Ring"
	add_child(ring)
	word = Label3D.new()
	word.name = "Word"
	word.text = String(row.get("word", ""))
	word.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	word.no_depth_test = true
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	word.offset = Vector2(WORD_GAP, 0.0)
	word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	word.width = WORD_WIDTH
	word.outline_size = WORD_OUTLINE
	word.outline_modulate = Palette.CHARCOAL
	word.modulate = color
	word.pixel_size = 0.012
	word.font_size = 64
	word.position = Vector3.UP * WORD_HEIGHT
	word.visible = false
	add_child(word)


static func _mast() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, 0.39, 0.25, COLUMN_HEIGHT, 8)
	for y in [-2.8, -1.5, 0.0, 1.5, 2.8]:
		PropMeshes.bevel_cyl(st, Vector3.UP * y, 0.62, 0.62, 0.4, 8)
		for i in 6:
			var bolt := Vector3(0.6, y, 0).rotated(Vector3.UP, i * TAU / 6.0)
			PropMeshes.bevel_box(st, bolt, Vector3.ONE * 0.14, 0.02)
	return st.commit()


static func _flare(color: Color) -> MeshInstance3D:
	var plume := MeshInstance3D.new()
	plume.name = "Flare"
	plume.mesh = PropMeshes.beam_cylinder_shell(1.35, 4.0)
	plume.position.y = COLUMN_HEIGHT * 0.5 + 2.0
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/presentation/landmark_beam.gdshader")
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("layer_alpha", FlashGuard.info(0.85))
	plume.material_override = mat
	return plume


func set_sight(scale: float) -> void:
	if column == null or (is_equal_approx(scale, 1.0) and is_equal_approx(column.scale.y, 1.0)):
		return
	var height := COLUMN_HEIGHT * scale
	column.scale = Vector3(1.0, scale, 1.0)
	column.position = Vector3.UP * height * 0.5
	glyph.position = Vector3.UP * (height + GLYPH_SIZE)
	word_reach = WORD_REACH * scale


func near(ball: Vector3) -> void:
	if word == null or not shown:
		return
	var reach := word_reach + (WORD_RELEASE_M if word.visible else 0.0)
	word.visible = Vector2(ball.x - global_position.x, ball.z - global_position.z).length_squared() <= reach * reach
	if word.visible and _tell_audio != null and not _tell_heard:
		_tell_heard = _tell_audio.play("interaction_found", 0.0, 1.0, "SFX", PresentationRows.heard(cue_record, _tell_audio.cue_context()))


func mount_signal(at: Vector3, size: float) -> void:
	_signal = SalvageSignal.mount(self, at, String(cue_record.shape), size)
	clear_caption_above(_signal.top_height())


func clear_caption_above(height: float) -> void:
	# The name sits beside the column, directly over the right-hand stall on approach.
	word.position.y = maxf(word.position.y, height + WORD_CLEARANCE_M)


func finish(won := false) -> void:
	shown = false
	if _signal != null:
		_signal.finish(won)
	for part in [column, glyph, ring, word]:
		if part != null:
			part.visible = false


func say(text: String) -> void:
	word.text = text


func ring_role(role: String) -> void:
	if ring == null:
		return
	ring.material_override = _solid(EventKinds.role_color(role), COLUMN_ENERGY)


func lit() -> bool:
	return shown and column.visible and glyph.visible and ring.visible


static func _glyph(shape: String, color: Color) -> Node3D:
	var root := Node3D.new()
	var mat := _solid(color, GLYPH_ENERGY)
	var view := MeshInstance3D.new()
	match shape:
		"cross":
			view.mesh = PropMeshes.activity_glyph_cross(GLYPH_SIZE)
		"diamond":
			view.mesh = PropMeshes.activity_glyph_diamond(GLYPH_SIZE)
		_:
			view.mesh = PropMeshes.activity_glyph_cube(GLYPH_SIZE)
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)
	return root


static func _veil(color: Color, alpha: float) -> Color:
	var out := color
	out.a = alpha
	return out


static func _solid(color: Color, emit: float) -> StandardMaterial3D:
	var key := "solid:%s:%s" % [color.to_html(), emit]
	if not _shared.has(key):
		_shared[key] = Palette.solid(color, emit)
	return _shared[key]


static func _unshaded(color: Color) -> StandardMaterial3D:
	var key := "unshaded:%s" % color.to_html()
	if not _shared.has(key):
		_shared[key] = Palette.unshaded(color)
	return _shared[key]


static func _column_material(color: Color) -> StandardMaterial3D:
	var key := "column:%s" % color.to_html()
	if not _shared.has(key):
		var mat := PropMeshes.weathered_material(color, 0.46, 0.65)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = COLUMN_FADE.x
		mat.distance_fade_max_distance = COLUMN_FADE.y
		_shared[key] = mat
	return _shared[key]


class Ring extends MultiMeshInstance3D:
	var radius: float

	func dash(index: int, ground: Callable) -> Transform3D:
		var angle := TAU * index / RING_DASHES
		var axes := Basis(Vector3.UP, -angle)
		var at := axes.x * radius
		at.y = 0.06
		if ground.is_valid() and is_inside_tree():
			var centre := to_global(at)
			var y := float(ground.call(centre.x, centre.z))
			at.y += y - global_position.y
			var next := to_global(at + axes.z)
			var rise := float(ground.call(next.x, next.z)) - y
			axes = axes.rotated(axes.x, -atan(rise))
		return Transform3D(axes, at)

	func seat(ground := Callable()) -> void:
		for index in multimesh.instance_count:
			multimesh.set_instance_transform(index, dash(index, ground))


static func make_ring(radius: float, color: Color) -> Ring:
	var mat := _solid(color, COLUMN_ENERGY)
	var dash_mesh := PropMeshes.activity_ring_dash(radius * TAU / float(RING_DASHES * 2))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash_mesh
	mm.instance_count = RING_DASHES
	var mmi := Ring.new()
	mmi.radius = radius
	mmi.multimesh = mm
	mmi.seat()
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = RING_VIEW_END_M
	mmi.visibility_range_end_margin = RING_VIEW_MARGIN_M
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mmi


static func gem(id_ref: String, beam_up := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Pay"
	var color := EventKinds.activity_color(id_ref)
	var stone := _glyph(String(EventKinds.activity_row(id_ref).get("shape", "none")), color)
	stone.scale = Vector3.ONE * 0.35
	stone.position = Vector3.UP * GEM_UP_M
	root.add_child(stone)
	if not beam_up:
		return root
	var beam := MeshInstance3D.new()
	beam.mesh = PropMeshes.activity_pay_beam(0.35, 14.0)
	beam.material_override = _unshaded(_veil(color, BEAM_ALPHA))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3.UP * 7.0
	root.add_child(beam)
	return root
