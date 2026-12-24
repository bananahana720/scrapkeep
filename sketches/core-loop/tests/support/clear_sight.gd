extends RefCounted
# The see-through hole round the ball, worked out as assets/shaders/chase_clearance.gdshaderinc draws it.
# A headless run draws nothing, so a check that asks what hides the ball has to ask here.

const SHARED := "res://assets/shaders/chase_clearance.gdshaderinc"
const ASK := "#define CHASE_LIP_INSET "
# The texts `kept` copies. When one changes, bring `kept` up to date and then this.
const LIP_FORMULA := "b7ac8a3ed16aab94d889b4f29c825c36"
const HOLE_FORMULA := "73ecfba44dd16957238f0ccf967e18fe"
# More layers than ever stand between lens and ball.
const LAYERS := 12


# The text of one of the shader's functions, to be compared with the two above.
static func formula(function: String) -> String:
	var shared := (load(SHARED) as ShaderInclude).code
	var from := shared.find("float %s(" % function)
	return shared.substr(from, shared.find("\n}\n", from) + 3 - from)


# What stays drawn at a point: 0 is open, 1 is whole. `rim` is a bowl's lip as the shader takes it, its middle at
# lip height and then its radius, and zero where there is no bowl. `face` is the way out of the surface there: before an
# eye well under the ball an upright one opens lower down. Without it the surface counts as level ground.
static func kept(lens: Camera3D, ball: Vector3, point: Vector3, rim := Vector4.ZERO, inset := 0.4, jumpy := false, face := Vector3.ZERO) -> float:
	var eyes := lens.global_transform.affine_inverse()
	var eye := eyes * point
	var goal := eyes * ball
	var up := eyes.basis * Vector3.UP
	var share := eye.z / goal.z
	var whole := 1.0
	if rim.w > 0.0:
		var lip := Vector3(rim.x, rim.y, rim.z)
		var eye_out := (lens.global_position - lip) * Vector3(1, 0, 1)
		var at := point - lip
		var flat := at * Vector3(1, 0, 1)
		var beyond := smoothstep(rim.w - 0.3, rim.w + 0.7, eye_out.length())
		if jumpy:
			beyond = roundf(beyond)
		if at.y < 0.1 or flat.length() < rim.w - inset:
			beyond = 0.0
		var over := (eye - goal * share).dot(up)
		var outer := smoothstep(-0.6, 0.6, flat.normalized().dot(eye_out - flat))
		whole = 1.0 - beyond * smoothstep(-1.4, -0.8, over) * maxf(1.0 - smoothstep(0.88, 1.0, share), outer)
	if eye.z <= goal.z:
		return whole
	var aperture := lerpf(3.8, 1.18, share)
	var off := Vector2(eye.x - goal.x * share, eye.y - goal.y * share).length()
	var seen := smoothstep(0.85, 2.6, -eye.z) * lerpf(smoothstep(aperture, aperture + 1.35, off), 1.0, smoothstep(0.88, 1.0, share))
	var deck := -0.95 + 0.6 * maxf(0.95 - goal.dot(up), 0.0) * (1.0 - share)
	if face != Vector3.ZERO:
		var out := eyes.basis * face
		out *= -1.0 if out.dot(eye) > 0.0 else 1.0
		var under := goal.dot(up)
		var wall := (1.0 - smoothstep(0.35, 0.5, out.dot(up))) * (1.0 - smoothstep(0.4, 0.6, (goal - eye).dot(out)))
		deck -= under * (1.0 - share) * smoothstep(0.7, 0.95, under) * wall
	return minf(lerpf(1.0, seen, smoothstep(deck, deck + 0.5, (eye - goal).dot(up))), whole)


static func paint(part: GeometryInstance3D, mesh: Mesh, surface: int) -> ShaderMaterial:
	if part.material_override != null:
		return part.material_override as ShaderMaterial
	return (part.get_active_material(surface) if part is MeshInstance3D else mesh.surface_get_material(surface)) as ShaderMaterial


static func opens(part: GeometryInstance3D, mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		var worn := paint(part, mesh, i)
		if worn == null or not "chase_clearance" in worn.shader.code:
			return false
	return true


# How far inside the lip a paint already opens. The include says 0.4 m unless the shader asks for more.
static func asked(code: String) -> float:
	var at := code.find(ASK)
	return code.substr(at + ASK.length()).get_slice("\n", 0).to_float() if at >= 0 else 0.4


# The first solid thing that hides the ball's middle from the lens, or an empty hit. What opens for the ball is
# looked through, and so is every further thing behind it. A body counts as open when all that is drawn of it is.
static func hides(lens: Camera3D, ball: Vector3, but: Array[RID]) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(lens.global_position, ball)
	ray.exclude = but
	ray.hit_back_faces = true
	for layer in LAYERS:
		var hit: Dictionary = lens.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not _open(hit.collider) or kept(lens, ball, hit.position, Vector4.ZERO, 0.4, false, hit.normal) > 0.5:
			return hit
		if hit.position.distance_to(ball) < 0.05:
			return {}
		ray.from = hit.position + ray.from.direction_to(ball) * 0.02
	return {"collider": lens, "position": ray.from}


# A paint with `chase_cut_ridden` opens here as well: that rule spares only a face with the ball in front of it.
static func _open(body: Node) -> bool:
	var drawn := _drawn(body)
	return not drawn.is_empty() and drawn.all(func(part): return opens(part, part.mesh))


# A park's channels and mains are drawn by the part of the same name in their dress (pipe_look.gd), which hides what
# the solid body brought along.
static func _drawn(body: Node) -> Array[Node]:
	var out: Array[Node] = []
	for from in [body, body.get_parent().get_node_or_null("PipeLook/%s" % body.name)]:
		if from != null:
			out.append_array(from.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.is_visible_in_tree() and part.mesh != null))
	return out
