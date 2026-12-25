extends RefCounted
# What the eye sees most of: rays through the picture against the triangles of everything that is drawn near the eye. It
# needs no picture, so it runs without a screen. A paint that thins by the distance counts for what is left of it there.

const COLS := 24
const ROWS := 14


# Per drawn thing, by instance: {"share": how much of the picture it covers, "near": how near its box comes to the eye}.
static func of(view: Camera3D, parts: Array, reach := 12.0) -> Dictionary:
	var out := {}
	var eye := view.global_position
	var around := []
	for part: GeometryInstance3D in parts:
		for piece in _pieces(part):
			var box: AABB = piece.at * piece.mesh.get_aabb()
			if eye.clamp(box.position, box.end).distance_to(eye) > reach:
				continue
			var faces: TriangleMesh = piece.mesh.generate_triangle_mesh()
			if faces == null:
				continue
			around.append({"part": part, "box": box.grow(0.01), "in": piece.at.affine_inverse(), "faces": faces, "paint": _paint(part, piece.mesh)})
	var size := view.get_viewport().get_visible_rect().size
	for row in ROWS:
		for col in COLS:
			var way := view.project_ray_normal(Vector2((col + 0.5) / COLS, (row + 0.5) / ROWS) * size)
			var hits := []
			for thing in around:
				if not thing.box.has_point(eye) and thing.box.intersects_ray(eye, way) == null:
					continue
				var at := _hit(thing, eye, way, view.near)
				if at < INF:
					hits.append([at, thing])
			hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			var left := 1.0
			for hit in hits:
				var stays := left * kept(hit[1].part, hit[1].paint, hit[0], eye)
				if stays > 0.0:
					var id: int = hit[1].part.get_instance_id()
					out[id] = out.get(id, 0.0) + stays / (COLS * ROWS)
				left -= stays
	return out


# How much of this paint is left at this distance.
static func kept(part: GeometryInstance3D, paint: Material, far: float, eye: Vector3) -> float:
	if part.layers == 0 or part.transparency >= 1.0:
		return 0.0
	var plain := paint as BaseMaterial3D
	if plain != null:
		var by: float = part.global_position.distance_to(eye) if plain.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER else far
		var stays := plain.albedo_color.a if plain.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1.0
		if plain.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED:
			stays *= smoothstep(plain.distance_fade_min_distance, plain.distance_fade_max_distance, by)
		return stays
	var own := paint as ShaderMaterial
	if own == null or own.shader == null:
		return 1.0
	var left := 1.0
	var fade: Variant = own.get_shader_parameter("lens_fade")
	if fade is Vector2:
		left *= smoothstep(fade.x, fade.y, far)
	var value: Variant = part.get_instance_shader_parameter(&"near_kept")
	if value is Vector2 and own.shader.code.contains("near_kept") or value is Vector2 and own.shader.code.contains("ball_sight"):
		left *= value.x
	return left


static func _paint(part: GeometryInstance3D, mesh: Mesh) -> Material:
	if part.material_override != null:
		return part.material_override
	if part is MeshInstance3D and mesh.get_surface_count() > 0:
		return part.get_active_material(0)
	return mesh.surface_get_material(0) if mesh.get_surface_count() > 0 else null


# The first face that looks at the eye. A paint that shows both sides counts from behind too.
static func _hit(thing: Dictionary, eye: Vector3, way: Vector3, near: float) -> float:
	var paint: Material = thing.paint
	var both: bool = paint is BaseMaterial3D and paint.cull_mode == BaseMaterial3D.CULL_DISABLED or paint is ShaderMaterial and paint.shader != null and paint.shader.code.contains("cull_disabled")
	var to: Transform3D = thing.in
	var out := to.basis * way
	var from := to * (eye + way * near)
	for i in 6:
		var hit: Dictionary = thing.faces.intersect_ray(from, out.normalized())
		if hit.is_empty():
			return INF
		if both or hit.normal.dot(out) < 0.0:
			return (to.affine_inverse() * (hit.position as Vector3)).distance_to(eye)
		from = hit.position + out.normalized() * 0.002
	return INF


static func _pieces(part: GeometryInstance3D) -> Array:
	if not part.is_visible_in_tree():
		return []
	if part is MeshInstance3D:
		return [{"mesh": part.mesh, "at": part.global_transform}] if part.mesh != null else []
	var out := []
	if part is MultiMeshInstance3D and part.multimesh != null and part.multimesh.mesh != null and part.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
		var all: MultiMesh = part.multimesh
		var shown: int = all.visible_instance_count if all.visible_instance_count >= 0 else all.instance_count
		for i in shown if shown <= 400 else 0:
			out.append({"mesh": all.mesh, "at": part.global_transform * all.get_instance_transform(i)})
	return out
