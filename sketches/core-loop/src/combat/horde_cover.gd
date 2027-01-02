extends RefCounted

const HULL_GROUP := &"view_hull"
const PaintCopy := preload("res://src/core/paint_copy.gd")
const PartBox := preload("res://src/core/part_box.gd")
const Palette := preload("res://src/core/palette.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")

# Keep a small pool of the same opaque paint used for the far silhouettes.
# Stock materials stay on the scene nodes so attack lamps and hit paints
# keep animating. Only the draw that crosses the pilot gets a cutaway.
var _paints: Array[ShaderMaterial] = []
var _used := 0
var _open: Dictionary[int, bool] = {}
var _body := 0
var _part := 0

# The coat is laid on at the server, so nothing in the scene shows the engine that it will be needed. For each vertex
# layout and each line drawn after it, an unseen view wears it once:
# [the picture it was made in, the view, its paint, what it draws, the part it was made for].
const ASKED_A_PICTURE := 4
const LAYOUTS := &"layouts"
static var _ready_for := {}
static var _ahead: Array[Array] = []
# Parts that were to get a coat before the drawing had told the layout of their mesh.
static var _waiting: Dictionary[int, bool] = {}


static func reset_for_tests() -> void:
	_ready_for.clear()
	_waiting.clear()
	_let_go(INF)
	_ahead.clear()


# Would this view be opened without a stop?
static func is_ready(part: GeometryInstance3D) -> bool:
	return _missing(part).is_empty() and not _unanswered(part)


# For what may stand between the lens and the ball later on.
static func ready_coats(root: Node3D) -> void:
	if not root.is_inside_tree():
		return
	for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		_ready_coat(part)
	if root is GeometryInstance3D:
		_ready_coat(root)


static func _ready_coat(part: GeometryInstance3D) -> void:
	var missing := _missing(part)
	if _unanswered(part):
		_waiting[part.get_instance_id()] = true
	if missing.is_empty():
		return
	var drawn: Resource
	if part is MultiMeshInstance3D:
		drawn = part.multimesh
	else:
		drawn = (part as MeshInstance3D).mesh
	for row: Array in missing:
		_ready_for[row[0]] = true
		var paint := _new_coat()
		paint.next_pass = ModelKit.opened_pass(row[1])
		var view := RenderingServer.instance_create2(drawn.get_rid(), part.get_world_3d().scenario)
		RenderingServer.instance_set_visible(view, false)
		RenderingServer.instance_geometry_set_material_override(view, paint.get_rid())
		_ahead.append([Engine.get_process_frames(), view, paint, drawn, part.get_instance_id()])
	# Nothing may come after it that lets go: the last machine of a park, or the end of the game.
	if not part.tree_exiting.is_connected(_let_go_with):
		part.tree_exiting.connect(_let_go_with.bind(part.get_instance_id()), CONNECT_ONE_SHOT)


# What the engine does not have ready yet: [its name, the line drawn after it].
static func _missing(part: GeometryInstance3D) -> Array[Array]:
	var out: Array[Array] = []
	var many := part as MultiMeshInstance3D
	var one := part as MeshInstance3D
	var mesh := _mesh_of(part)
	if mesh == null:
		return out
	var how := 0 if many == null else 1 + int(many.multimesh.use_colors) + 2 * int(many.multimesh.use_custom_data)
	for i in mesh.get_surface_count():
		var own := part.material_override
		if own == null:
			own = one.get_active_material(i) if one != null else mesh.surface_get_material(i)
		if not _takes_coat(own):
			continue
		var layout: Variant = _layout(mesh, i)
		if layout == null:
			continue
		var kind := [how, layout]
		var after := own.next_pass
		while after is ShaderMaterial and after.shader != null:
			kind.append(after.shader.get_instance_id())
			after = after.next_pass
		if not _ready_for.has(kind):
			out.append([kind, own.next_pass])
	return out


# Meshes made by hand do not tell their layout themselves. Only the drawing knows it, and each mesh is asked about once.
# Where the drawing has a thread of its own the answer comes later, and the parts that wait for it get their coat then.
static func _layout(mesh: Mesh, surface: int) -> Variant:
	if mesh is ArrayMesh:
		return Vector2i(mesh.surface_get_primitive_type(surface), mesh.surface_get_format(surface) & 0x7fffffff)
	if mesh is PrimitiveMesh:
		return "shape"
	var known: Dictionary = mesh.get_meta(LAYOUTS, {})
	if not known.has(surface):
		known[surface] = null
		mesh.set_meta(LAYOUTS, known)
		if RenderingServer.is_on_render_thread():
			known[surface] = _read_layout(mesh.get_rid(), surface)
		else:
			RenderingServer.call_on_render_thread(_ask_layout.bind(mesh.get_rid(), surface, _know.bind(known, surface)))
	return known[surface]


static func _read_layout(mesh: RID, surface: int) -> Vector2i:
	var row := RenderingServer.mesh_get_surface(mesh, surface)
	return Vector2i(row.primitive, int(row.format) & 0x7fffffff)


static func _ask_layout(mesh: RID, surface: int, done: Callable) -> void:
	done.call_deferred(_read_layout(mesh, surface))


static func _know(layout: Vector2i, known: Dictionary, surface: int) -> void:
	known[surface] = layout
	var waited := _waiting
	_waiting = {}
	for id in waited:
		var part := instance_from_id(id) as GeometryInstance3D
		if part != null and part.is_inside_tree():
			_ready_coat(part)


static func _mesh_of(part: GeometryInstance3D) -> Mesh:
	var many := part as MultiMeshInstance3D
	if many != null:
		return many.multimesh.mesh if many.multimesh != null else null
	return (part as MeshInstance3D).mesh if part is MeshInstance3D else null


static func _unanswered(part: GeometryInstance3D) -> bool:
	var mesh := _mesh_of(part)
	if mesh == null:
		return false
	var known: Dictionary = mesh.get_meta(LAYOUTS, {})
	return known.values().any(func(layout: Variant) -> bool: return layout == null)


static func _let_go(before: float) -> void:
	while not _ahead.is_empty() and _ahead[0][0] < before:
		RenderingServer.free_rid(_ahead.pop_front()[1])


static func _let_go_with(part_id: int) -> void:
	for row: Array in _ahead.filter(func(each: Array) -> bool: return each[4] == part_id):
		RenderingServer.free_rid(row[1])
		_ahead.erase(row)


# A few views each picture, always on from the last one: a machine comes up to the lens long after it is first seen.
func _look_ahead(bodies: Array, hulls: Array) -> void:
	_let_go(Engine.get_process_frames() - 2)
	var parts := hulls
	if _body < bodies.size():
		var body := bodies[_body] as Enemy if is_instance_valid(bodies[_body]) else null
		parts = body.hull_parts() if body != null and not body.is_dead() else []
	for i in range(_part, mini(_part + ASKED_A_PICTURE, parts.size())):
		if is_instance_valid(parts[i]) and parts[i].is_inside_tree():
			_ready_coat(parts[i])
	_part += ASKED_A_PICTURE
	if _part >= parts.size():
		_part = 0
		_body = _body + 1 if _body < bodies.size() else 0


# A boss hull can span many metres beyond the enemy's own bounds.
# Register the moving pieces once and let the usual per-pixel mask open
# just the part crossing the player, without changing any collision layer.
static func register_hull(host: Node3D) -> void:
	for mesh in host.find_children("*", "MeshInstance3D", true, false):
		if mesh is MeshInstance3D and mesh.mesh != null:
			mesh.add_to_group(HULL_GROUP)


func covers(part: GeometryInstance3D) -> bool:
	return _open.has(part.get_instance_id())


func clear() -> void:
	for id in _open:
		var part := instance_from_id(id) as GeometryInstance3D
		if part == null:
			continue
		var instance := part.get_instance()
		if _open[id]:
			var mat := part.material_override
			RenderingServer.instance_geometry_set_material_override(instance, mat.get_rid() if mat != null else RID())
		elif part is MeshInstance3D and part.mesh != null:
			for i in part.mesh.get_surface_count():
				var mat := (part as MeshInstance3D).get_surface_override_material(i)
				RenderingServer.instance_set_surface_override_material(instance, i, mat.get_rid() if mat != null else RID())
	_open.clear()


func present(bodies: Array, eye: Vector3, ball: Vector3, radius: float, hulls: Array = [], near: NearLens = null) -> void:
	_look_ahead(bodies, hulls)
	var distance := eye.distance_to(ball)
	if distance <= radius:
		clear()
		return
	_used = 0
	var toward := (eye - ball) / distance
	var seen: Dictionary[int, bool] = {}
	for candidate in bodies:
		if not is_instance_valid(candidate):
			continue
		var body := candidate as Enemy
		if body == null or body.is_proxy_rendered() or body.is_dead():
			continue
		var center: Vector3 = body.global_position - ball
		var reach: float = body.hull_reach()
		var ahead := clampf(center.dot(toward), 0.0, distance)
		var thin := near != null and near.thins(body)
		# The machine may be out of the way while what it laid down at the ball is not.
		var apart := body.part_apart()
		var aside := center.distance_squared_to(toward * ahead) > reach * reach
		if aside and not thin and apart == null:
			continue
		for piece: Variant in body.hull_parts():
			# A shed armour plate can disappear between two draws.
			if not is_instance_valid(piece) or piece.get_meta(NearLens.WHOLE, false):
				continue
			var laid := NearLens.lies_apart(piece, apart)
			if aside and not thin and not laid:
				continue
			# A laid down plate fades at the lens too, beside the line to the ball.
			_consider(piece, eye, ball, toward, distance, radius, seen, ModelKit.LENS_FADE.y if laid else 0.0, thin and not laid)
	for part in hulls:
		_consider(part, eye, ball, toward, distance, radius, seen)
	clear()
	_open = seen


func _consider(part: GeometryInstance3D, eye: Vector3, ball: Vector3, toward: Vector3, distance: float,
		radius: float, seen: Dictionary[int, bool], at_lens := 0.0, always := false) -> void:
	if seen.has(part.get_instance_id()) or NearLens.left_to_itself(part):
		return
	if part.layers == 0 or not part.is_visible_in_tree() or (part is MeshInstance3D and part.mesh == null):
		return
	var box := part.global_transform * PartBox.of(part)
	if not always and not (at_lens > 0.0 and box.grow(at_lens).has_point(eye)) and not _crosses(part, box, eye, ball, toward, distance, radius):
		return
	if _paint(part):
		var id := part.get_instance_id()
		_open.erase(id)
		seen[id] = part.material_override != null or part is MultiMeshInstance3D


# Does it lie on the line from the ball to the lens?
func _crosses(part: GeometryInstance3D, box: AABB, eye: Vector3, ball: Vector3, toward: Vector3, distance: float, radius: float) -> bool:
	var at := box.get_center() - ball
	var depth := at.dot(toward)
	var extent := box.size.dot(toward.abs()) * 0.5
	if depth + extent <= 0.0 or depth - extent >= distance:
		return false
	# Restore outside the outer rim, clear inside it. The shader makes
	# the exact cut per pixel and keeps the rest of the shape solid.
	var margin := radius * (2.0 if covers(part) else 1.6)
	return box.grow(margin).intersects_segment(ball, eye) is Vector3


func _paint(part: GeometryInstance3D) -> bool:
	var instance := part.get_instance()
	var source := part.material_override
	if part is MultiMeshInstance3D and source == null:
		var mm := (part as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null or mm.mesh.get_surface_count() != 1:
			return false
		source = mm.mesh.surface_get_material(0)
	if source != null:
		var coat := _coat(source)
		if not coat.is_valid():
			return false
		RenderingServer.instance_geometry_set_material_override(instance, coat)
		return true
	var hull := part as MeshInstance3D
	if hull == null:
		return false
	var painted := false
	for i in hull.mesh.get_surface_count():
		var coat := _coat(hull.get_active_material(i))
		if coat.is_valid():
			RenderingServer.instance_set_surface_override_material(instance, i, coat)
			painted = true
	return painted


static func _takes_coat(source: Material) -> bool:
	return source is BaseMaterial3D or (source is ShaderMaterial and BodyPixels.is_weathered(source.shader))


static func _new_coat() -> ShaderMaterial:
	return PaintCopy.of(ModelKit.shared_archetype_material("foreground"))


func _coat(source: Material) -> RID:
	if not _takes_coat(source):
		return RID()
	var weathered := source is ShaderMaterial
	if _used == _paints.size():
		_paints.append(_new_coat())
	var paint := _paints[_used]
	_used += 1
	# Lines and worn edges are the machine's own: none is added and none is lost.
	paint.set_shader_parameter("single_pass_outline", false)
	var after := ModelKit.opened_pass(source.next_pass)
	if paint.next_pass != after:
		paint.next_pass = after
	var atlas: bool = not weathered and HordeSkin.uses_atlas(source)
	var textured: bool = not weathered and source.albedo_texture != null
	paint.set_shader_parameter("use_uv_atlas", atlas)
	paint.set_shader_parameter("painted_tex", source.albedo_texture if textured else Palette.painted_texture())
	paint.set_shader_parameter("finish_rows", source.metallic_texture if atlas else null)
	if weathered:
		# Painted metal with a wear mask stores the finish in shader fields.
		paint.set_shader_parameter("lens_fade", LoosePaint.fade_of(source))
		paint.set_shader_parameter("base_albedo", source.get_shader_parameter("base_albedo"))
		paint.set_shader_parameter("use_own_uv", false)
		paint.set_shader_parameter("use_vertex_color", false)
		paint.set_shader_parameter("use_painted_tex", true)
		paint.set_shader_parameter("tex_scale", 0.5)
		paint.set_shader_parameter("mat_roughness", source.get_shader_parameter("base_roughness"))
		paint.set_shader_parameter("mat_metallic", source.get_shader_parameter("base_metallic"))
		paint.set_shader_parameter("mat_specular", 0.5)
		paint.set_shader_parameter("surface_glow", Vector3.ZERO)
		paint.set_shader_parameter("use_glow_mask", false)
		paint.set_shader_parameter("surface_opacity", 1.0)
		return paint.get_rid()
	copy_paint(paint, source)
	return paint.get_rid()


# The coat takes over what a machine's own paint shows now.
static func copy_paint(paint: ShaderMaterial, source: BaseMaterial3D) -> void:
	# What came loose and still hangs on him thins further off than his plates.
	paint.set_shader_parameter("lens_fade", LoosePaint.fade_of(source))
	paint.set_shader_parameter("base_albedo", source.albedo_color)
	paint.set_shader_parameter("use_vertex_color", source.vertex_color_use_as_albedo)
	paint.set_shader_parameter("use_painted_tex", source.albedo_texture != null)
	paint.set_shader_parameter("tex_scale", source.uv1_scale.x)
	var by_uv := source.albedo_texture != null and not source.uv1_triplanar
	paint.set_shader_parameter("use_own_uv", by_uv)
	if by_uv:
		paint.set_shader_parameter("own_uv", Vector4(source.uv1_scale.x, source.uv1_scale.y, source.uv1_offset.x, source.uv1_offset.y))
	paint.set_shader_parameter("mat_roughness", source.roughness)
	paint.set_shader_parameter("mat_metallic", source.metallic)
	paint.set_shader_parameter("mat_specular", source.metallic_specular)
	var glow := source.emission.srgb_to_linear() * source.emission_energy_multiplier if source.emission_enabled else Color.BLACK
	paint.set_shader_parameter("surface_glow", Vector3(glow.r, glow.g, glow.b))
	# A plate lights only its rim.
	var masked := source.emission_enabled and source.emission_texture != null
	paint.set_shader_parameter("use_glow_mask", masked)
	if masked:
		paint.set_shader_parameter("glow_mask", source.emission_texture)
		paint.set_shader_parameter("glow_mask_adds", source.emission_energy_multiplier if source.emission_operator == BaseMaterial3D.EMISSION_OP_ADD else 0.0)
	paint.set_shader_parameter("surface_opacity", source.albedo_color.a if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1.0)
