extends RefCounted

const HULL_GROUP := &"view_hull"
const ALSO_WORN := &"also_worn"
const Palette := preload("res://src/core/palette.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const Weathered := preload("res://assets/shaders/craft_master_weathering.gdshader")
const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const OpenedPaint := preload("res://src/combat/opened_paint.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

# Keep a small pool of the same opaque paint used for the far silhouettes.
# Stock materials stay on the scene nodes so attack lamps and hit paints
# keep animating. Only the draw that crosses the pilot gets a cutaway.
# One coat for each paint, kept for as long as something wears it.
var _coats: Dictionary[Material, ShaderMaterial] = {}
var _worn: Dictionary[Material, int] = {}
var _spare: Array[ShaderMaterial] = []
var _beat := 0
var _open: Dictionary[int, bool] = {}


# A boss hull can span many metres beyond the enemy's own bounds.
# Register the moving pieces once and let the usual per-pixel mask open
# just the part crossing the player, without changing any collision layer.
static func register_hull(host: Node3D) -> void:
	for mesh in host.find_children("*", "MeshInstance3D", true, false):
		if mesh is MeshInstance3D and mesh.mesh != null:
			mesh.add_to_group(HULL_GROUP)


# A lamp that lights up wears another paint than at loading. Whoever changes it names all it will wear.
static func also_wears(part: MeshInstance3D, paints: Array) -> void:
	if part != null:
		part.set_meta(ALSO_WORN, paints)


# Stands a copy of each part beside it, as it looks while the ball shows through. The warm-up draws them at loading, so
# that nothing is compiled when a machine first opens in a fight.
# Parts of a live body go to a holder of their own. `both_lights`: once as they are, once with their light switched over,
# because that is another text of the engine's.
static func stand_open(parts: Array, holder: Node3D = null, both_lights := false) -> Array[Material]:
	var cover := new()
	for part: Variant in parts:
		if not is_instance_valid(part) or (part is MeshInstance3D and part.mesh == null) or (part is MultiMeshInstance3D and (part.multimesh == null or part.multimesh.mesh == null)):
			continue
		for switched: bool in ([false, true] if both_lights else [false]):
			_stand_copy(cover, part, holder, switched)
		for paint: Material in part.get_meta(ALSO_WORN, []):
			_stand_copy(cover, part, holder, false, paint)
	var coats: Array[Material] = []
	coats.assign(cover._coats.values())
	# The switched paints too: while one lives, the engine keeps what it made for it.
	coats.append_array(cover._coats.keys())
	return coats


static func _stand_copy(cover: RefCounted, part: GeometryInstance3D, holder: Node3D, switched: bool, instead: Material = null) -> void:
	var many := part as MultiMeshInstance3D
	var mesh: Mesh = many.multimesh.mesh if many != null else (part as MeshInstance3D).mesh
	var worn: Array[Material] = []
	var over: Material = instead if instead != null else part.material_override
	if over != null or many != null:
		worn.append(over if over != null else mesh.surface_get_material(0))
	else:
		for i in mesh.get_surface_count():
			worn.append((part as MeshInstance3D).get_active_material(i))
	if switched:
		if not worn.any(func(paint): return paint is BaseMaterial3D):
			return
		for i in worn.size():
			if worn[i] is BaseMaterial3D:
				worn[i] = worn[i].duplicate()
				worn[i].emission_enabled = not worn[i].emission_enabled
	var copy: GeometryInstance3D = MultiMeshInstance3D.new() if many != null else MeshInstance3D.new()
	copy.name = part.name + ("SwitchedOpen" if switched else "Open")
	copy.layers = part.layers
	copy.transform = part.transform
	copy.cast_shadow = part.cast_shadow
	if many != null:
		(copy as MultiMeshInstance3D).multimesh = many.multimesh
	else:
		(copy as MeshInstance3D).mesh = mesh
		(copy as MeshInstance3D).skin = (part as MeshInstance3D).skin
	(holder if holder != null else part.get_parent()).add_child(copy)
	if part is MeshInstance3D:
		var bones := part.get_node_or_null(part.skeleton)
		if bones != null:
			(copy as MeshInstance3D).skeleton = copy.get_path_to(bones)
	for i in worn.size():
		if not cover._coat(worn[i]).is_valid():
			continue
		if over != null or many != null:
			copy.material_override = cover._coats[worn[i]]
		else:
			(copy as MeshInstance3D).set_surface_override_material(i, cover._coats[worn[i]])


func covers(part: GeometryInstance3D) -> bool:
	return _open.has(part.get_instance_id())


func coat_count() -> int:
	return _coats.size()


# What a part shows in this paint while the ball shows through. Null when it has not opened.
func coat_of(source: Material) -> ShaderMaterial:
	return _coats.get(source)


# The paints whose coat is only the nearest look, because the engine gave no text for them.
func guessed() -> Array[String]:
	var near: Shader = ModelKit.shared_archetype_material("foreground").shader
	var names: Array[String] = []
	for source in _coats:
		if _coats[source].shader == near:
			names.append(source.resource_name)
	return names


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
	var distance := eye.distance_to(ball)
	if distance <= radius:
		clear()
		return
	_beat += 1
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
			if not is_instance_valid(piece):
				continue
			var laid := NearLens.lies_apart(piece, apart)
			if aside and not thin and not laid:
				continue
			_consider(piece, eye, ball, toward, distance, radius, seen, thin and not laid)
	for part in hulls:
		_consider(part, eye, ball, toward, distance, radius, seen)
	clear()
	_open = seen
	if _beat % 16 == 0:
		for source: Material in _coats.keys():
			if _beat - _worn[source] > 4:
				_spare.append(_coats[source])
				_coats.erase(source)
				_worn.erase(source)


func _consider(part: GeometryInstance3D, eye: Vector3, ball: Vector3, toward: Vector3, distance: float,
		radius: float, seen: Dictionary[int, bool], always := false) -> void:
	if seen.has(part.get_instance_id()):
		return
	if part.layers == 0 or not part.is_visible_in_tree() or (part is MeshInstance3D and part.mesh == null):
		return
	var box := part.global_transform * part.get_aabb()
	if not always and not _at_lens(box, eye) and not _crosses(part, box, eye, ball, toward, distance, radius):
		return
	if _paint(part):
		var id := part.get_instance_id()
		_open.erase(id)
		seen[id] = part.material_override != null or part is MultiMeshInstance3D


# The coat fades what is this near to the lens, beside the line to the ball too. It goes on where that fade
# still shows everything, so a part that then crosses the line does not change all at once.
func _at_lens(box: AABB, eye: Vector3) -> bool:
	return eye.clamp(box.position, box.end).distance_squared_to(eye) < ModelKit.LENS_FADE.y * ModelKit.LENS_FADE.y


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


func _coat(source: Material) -> RID:
	var weathered: bool = source is ShaderMaterial and source.shader == Weathered
	if not weathered and not source is BaseMaterial3D:
		return RID()
	var paint: ShaderMaterial = _coats.get(source)
	if _worn.get(source, -1) == _beat:
		return paint.get_rid()
	_worn[source] = _beat
	var fresh := paint == null
	if fresh:
		paint = _spare.pop_back() if not _spare.is_empty() else ModelKit.shared_archetype_material("foreground").duplicate()
		_coats[source] = paint
	# Lines and worn edges are the machine's own: none is added and none is lost.
	paint.set_shader_parameter("single_pass_outline", false)
	var after := ModelKit.opened_pass(source.next_pass)
	if paint.next_pass != after:
		paint.next_pass = after
	if OpenedPaint.wear(paint, source, fresh):
		return paint.get_rid()
	# The engine has not given its own text: the nearest look instead.
	paint.shader = ModelKit.shared_archetype_material("foreground").shader
	var atlas := HordeSkin.uses_atlas(source)
	paint.set_shader_parameter("use_uv_atlas", atlas)
	paint.set_shader_parameter("painted_tex", source.albedo_texture if source.albedo_texture != null else Palette.painted_texture())
	paint.set_shader_parameter("finish_rows", source.metallic_texture if atlas else null)
	copy_paint(paint, source)
	return paint.get_rid()


# The coat takes over what a machine's own paint shows now.
static func copy_paint(paint: ShaderMaterial, source: BaseMaterial3D) -> void:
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
