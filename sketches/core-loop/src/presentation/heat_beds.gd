extends RefCounted
# The ground of a fire and of a pool as they are drawn (heat_view.gd). What is drawn ends where a ball begins to take heat or
# to be quenched, but its edge is soft and moves: flames all along a fire, a pale line of water along a pool.

const HeatWorks := preload("res://src/world/heat_works.gd")
const Hearths := preload("res://src/presentation/hearths.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BED := preload("res://assets/shaders/fire_bed.gdshader")
const TONGUE := preload("res://assets/shaders/fire_tongue.gdshader")
const POOL := preload("res://assets/shaders/quench_pool.gdshader")

const FLAME_M := 3.2
# Over a small hearth they are no higher than this part of its narrow side.
const FLAME_SHARE := 0.3
# As much again for a kiln that is being fired.
const FIRED_MORE := 1.2
# Flames along the edge are so far apart, and stand so far inside it. Within, there is one on so many metres each way.
const EDGE_BIT_M := 1.0
const EDGE_IN_M := Vector2(0.4, 1.5)
const INNER_BIT_M := 3.0
# In a built hearth they are tongues where the coal is fresh and low licks where it has burnt through: least and most of the full height.
const LICK := Vector2(0.16, 0.36)
const TONGUE_HIGH := Vector2(0.55, 1.05)
# When it goes out its flames lose this part of their height, and its coals go from HOT and STRAW, as the shader has them, to EMBER.
const OUT_LOW := 0.9
const HOT := Vector3(1.5, 0.46, 0.07)
const STRAW := Vector3(2.3, 1.78, 1.0)
const EMBER := Vector3(0.3, 0.05, 0.01)
const BLUE_LOOK := {"hot": Vector3(0.08, 0.30, 1.6), "straw": Vector3(0.75, 1.35, 2.4), "cool": Vector3(0.012, 0.018, 0.05), "low_fire": Vector3(0.25, 0.55, 1.8), "high_fire": Vector3(0.03, 0.08, 1.0)}
# The bed of water too deep to see its salt.
const DARK_BED := Color(0.08, 0.16, 0.22)


# Coals. The flames are its child. With the height of the ground at x, z given it is a hearth built in it, fire on open ground without.
static func fire(r: Dictionary, land := Callable()) -> MeshInstance3D:
	var bed := _bed(r, BED)
	if land.is_valid():
		(bed.material_override as ShaderMaterial).set_shader_parameter("rooms", Vector2(Hearths.rooms(r.size)))
		bed.add_child(Hearths.build(r, sheet_over(r, land)))
	var flames := MultiMeshInstance3D.new()
	flames.name = "Flames"
	flames.multimesh = _stand(r, land.is_valid())
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.material_override = _look(TONGUE)
	flames.custom_aabb = bed.mesh.get_aabb().grow(FLAME_M * (1.0 + FIRED_MORE))
	bed.add_child(flames)
	if _row(r).has("top"):
		for shade: String in BLUE_LOOK:
			var part: GeometryInstance3D = (bed as GeometryInstance3D) if shade in ["hot", "straw", "cool"] else (flames as GeometryInstance3D)
			var look: ShaderMaterial = part.material_override
			look.set_shader_parameter(shade, BLUE_LOOK[shade])
	burn_high(bed, r, 0.0)
	return bed


static func _row(r: Dictionary) -> Dictionary:
	return r.row


# `still` is water that nothing stirs: it mirrors the night, and its white bed shows along the shore.
static func pool(r: Dictionary, still := false, deep := false) -> MeshInstance3D:
	var out := _bed(r, POOL)
	var look: ShaderMaterial = out.material_override
	look.set_shader_parameter("still", 1.0 if still else 0.0)
	if deep:
		look.set_shader_parameter("white_bed", DARK_BED)
	return out


# `more` is 0 at rest and 1 when the kiln it belongs to is fired.
static func burn_high(bed: Node3D, r: Dictionary, more: float) -> void:
	var high := minf(FLAME_M, minf(r.size.x, r.size.z) * FLAME_SHARE) * (1.0 + FIRED_MORE * more)
	var flames: GeometryInstance3D = bed.get_node("Flames")
	var look: ShaderMaterial = flames.material_override
	if look.get_shader_parameter("high_m") != high:
		look.set_shader_parameter("high_m", high)


# A fire that lasts only a while goes down at its end: `left` is 1 as long as it burns in full, and 0 when it is out.
static func go_down(bed: Node3D, r: Dictionary, left: float) -> void:
	burn_high(bed, r, (left - 1.0) * OUT_LOW / FIRED_MORE)
	if left < 1.0:
		var coals: ShaderMaterial = (bed as GeometryInstance3D).material_override
		coals.set_shader_parameter("hot", EMBER.lerp(HOT, left))
		coals.set_shader_parameter("straw", EMBER.lerp(STRAW, left))


# Once round where it begins to burn, on the ground, in the bed's own metres, `inside` it.
static func edge(r: Dictionary, bit_m: float, inside := Callable()) -> PackedVector3Array:
	var ground := _points(r)
	var half := Vector2(r.size.x, r.size.z) * 0.5
	var out := PackedVector3Array()
	for side: Array in [[Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, 1), Vector2(-1, -1)]]:
		var from: Vector2 = side[0] * half
		var to: Vector2 = side[1] * half
		var inward: Vector2 = -(side[0] + side[1]) * 0.5
		var bits := maxi(1, roundi(from.distance_to(to) / bit_m))
		for i in bits:
			var p: Vector2 = from.lerp(to, (i + 0.5) / bits) + inward * (inside.call() if inside.is_valid() else 0.0)
			var _added := out.append(_on_ground(r, ground, p))
	return out


# Where its flames stand.
static func feet(r: Dictionary) -> PackedVector3Array:
	var ground := _points(r)
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(r.frame.origin)
	var most := 0.4 * minf(r.size.x, r.size.z)
	var out := edge(r, EDGE_BIT_M, func() -> float: return minf(chance.randf_range(EDGE_IN_M.x, EDGE_IN_M.y), most))
	var half := Vector2(r.size.x, r.size.z) * 0.5 - Vector2.ONE * EDGE_IN_M.y
	var x := -half.x
	while x < half.x:
		var z := -half.y
		while z < half.y:
			var p := Vector2(x, z) + Vector2(chance.randf(), chance.randf()) * INNER_BIT_M
			if absf(p.x) < half.x and absf(p.y) < half.y:
				var _added := out.append(_on_ground(r, ground, p))
			z += INNER_BIT_M
		x += INNER_BIT_M
	return out


# The height of its sheet, in its own metres: over the ground outside of it as high as over the ground in it.
static func sheet_over(r: Dictionary, land: Callable) -> Callable:
	var points := _points(r)
	var half := Vector2(r.size.x, r.size.z) * 0.5
	return func(p: Vector2) -> float:
		if absf(p.x) <= half.x and absf(p.y) <= half.y:
			return _on_ground(r, points, p).y
		var at: Vector3 = r.frame * Vector3(p.x, 0.0, p.y)
		at.y = land.call(at.x, at.z) + HeatWorks.SHEET_UP_M
		return (r.inverse * at).y


static func _stand(r: Dictionary, built: bool) -> MultiMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(r.frame.origin)
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = card
	var at := feet(r)
	many.instance_count = at.size()
	for i in at.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
		var wide := chance.randf_range(0.7, 1.4)
		var high := chance.randf_range(0.45, 1.25)
		if built:
			var fresh := Hearths.fresh(r.size, Vector2(at[i].x, at[i].z))
			high = lerpf(chance.randf_range(LICK.x, LICK.y), chance.randf_range(TONGUE_HIGH.x, TONGUE_HIGH.y), fresh)
			wide *= lerpf(0.4, 0.85, fresh)
		many.set_instance_custom_data(i, Color(chance.randf(), wide, high, 0.0))
	return many


static func _bits(r: Dictionary) -> Vector2i:
	return r.row.sheet.bits if _row(r).has("sheet") else Vector2i.ONE


# The points of the ground it lies on, in its own metres, row by row.
static func _points(r: Dictionary) -> PackedVector3Array:
	if _row(r).has("sheet"):
		return r.inverse * r.row.sheet.points
	var top: float = HeatWorks.SUNK_M[r.kind] - r.size.y * 0.5 + HeatWorks.SHEET_UP_M
	var out := PackedVector3Array()
	for z: float in [-0.5, 0.5]:
		for x: float in [-0.5, 0.5]:
			var _added := out.append(Vector3(x * r.size.x, top, z * r.size.z))
	return out


static func _on_ground(r: Dictionary, ground: PackedVector3Array, p: Vector2) -> Vector3:
	var bits := _bits(r)
	var i := clampf((p.x / r.size.x + 0.5) * bits.x, 0.0, bits.x - 0.001)
	var j := clampf((p.y / r.size.z + 0.5) * bits.y, 0.0, bits.y - 0.001)
	var at := int(j) * (bits.x + 1) + int(i)
	var near := lerpf(ground[at].y, ground[at + 1].y, fposmod(i, 1.0))
	var far := lerpf(ground[at + bits.x + 1].y, ground[at + bits.x + 2].y, fposmod(i, 1.0))
	return Vector3(p.x, lerpf(near, far, fposmod(j, 1.0)), p.y)


static func _bed(r: Dictionary, shader: Shader) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = _skin(_points(r), _bits(r), r.row.sheet.over if _row(r).has("sheet") else PackedFloat32Array())
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := _look(shader)
	out.material_override = look
	look.set_shader_parameter("half_m", Vector2(r.size.x, r.size.z) * 0.5)
	# Under the flames and the steam that stand on it.
	look.render_priority = -1
	return out


static func _look(shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return out


# The first UV is how far a place is over the ground.
static func _skin(ground: PackedVector3Array, bits: Vector2i, over: PackedFloat32Array) -> ArrayMesh:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ground.size():
		skin.set_uv(Vector2(over[i] if not over.is_empty() else 1.0, 0.0))
		skin.add_vertex(ground[i])
	for j in bits.y:
		for i in bits.x:
			var at := j * (bits.x + 1) + i
			for k: int in [at, at + 1, at + bits.x + 1, at + 1, at + bits.x + 2, at + bits.x + 1]:
				skin.add_index(k)
	skin.generate_normals()
	return skin.commit()
