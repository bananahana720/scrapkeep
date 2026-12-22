extends RefCounted

# Meshes and paint for the Pit hoist. Plain shapes: riveted iron for what moves, timber for what stands.

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")

const SHEAVE_UP := 116.0
const ROPE_RADIUS := 0.16

var _paint := {}


func iron() -> StandardMaterial3D:
	return _plain("iron", Palette.RUST.lerp(Palette.CHARCOAL, 0.25), 0.4)


func bright_iron() -> StandardMaterial3D:
	return _plain("bright", Palette.AMBER, 0.2)


func dark_iron() -> StandardMaterial3D:
	return _plain("dark", Palette.CHARCOAL.lightened(0.12), 0.4)


func timber() -> StandardMaterial3D:
	return _plain("timber", Palette.SANDSTONE.darkened(0.28), 0.0)


func spoil() -> StandardMaterial3D:
	var ground := ParkDefs.QUARRY_GROUND
	# The rig sits outside Terrain3D. Carry its basalt colour map and the
	# copper multiplier from pit_strata across the seam at the foot.
	var ore: Color = ground.tint * ground.basalt * Color(1.48, 1.18, 0.94)
	return _surface(ground.maps[0], ore, ground.metres[0], true)


func sleeper() -> StandardMaterial3D:
	return _surface("w2_timber_shoring", Color(1.12, 1.08, 1.04), 2.4, false)


func loose_rock() -> StandardMaterial3D:
	return _plain("rock", Palette.SANDSTONE.darkened(0.4), 0.0)


func _surface(id: String, tint: Color, metres: float, world: bool) -> StandardMaterial3D:
	if _paint.has(id):
		return _paint[id]
	var mat := StandardMaterial3D.new()
	mat.resource_name = "pit_hoist_" + id
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = tint
	mat.albedo_texture = load("res://assets/textures/pbr/nb3_%s_albedo.png" % id)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = world
	mat.uv1_scale = Vector3.ONE / metres
	mat.normal_texture = Palette.look_normal(id)
	mat.normal_enabled = true
	mat.roughness_texture = Palette.look_roughness(id)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_paint[id] = mat
	return mat


func rope() -> StandardMaterial3D:
	return _plain("rope", Palette.CABLE, 0.3)


func _plain(key: String, colour: Color, metal: float) -> StandardMaterial3D:
	if _paint.has(key):
		return _paint[key]
	var mat := StandardMaterial3D.new()
	mat.resource_name = "pit_hoist_" + key
	mat.albedo_color = colour
	mat.metallic = metal
	mat.roughness = 0.72
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 3.0
	_paint[key] = mat
	return mat


# The cage and flying props can cross the lens. Leave the running surfaces opaque.
static func at_lens(paint: StandardMaterial3D, clearance := 0.0) -> StandardMaterial3D:
	var copy: StandardMaterial3D = paint.duplicate()
	EnemyModelKit.fade_at_lens(copy, clearance)
	return copy


static func skin(faces: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in faces:
		st.add_vertex(point)
	st.generate_normals()
	return st.commit()


static func view(mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	return node


static func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func drum(radius: float, height: float, sides := 24) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


# One grated leaf of the deck: bars across an eighth of the ring, open between them.
static func deck_leaf(inner: float, outer: float, thick: float, from: float, to: float, rise: Callable) -> ArrayMesh:
	var faces := PackedVector3Array()
	var bars := 9
	for k in bars:
		var r0 := lerpf(inner, outer, float(k) / bars)
		var r1 := r0 + (outer - inner) / bars * 0.72
		for j in 3:
			var a := lerpf(from, to, j / 3.0)
			var b := lerpf(from, to, (j + 1) / 3.0)
			_slab(faces, [_polar(r0, a, rise), _polar(r0, b, rise), _polar(r1, b, rise), _polar(r1, a, rise)], thick)
		for edge in [from + 0.02, to - 0.02]:
			_slab(faces, [_polar(r0, edge - 0.02, rise), _polar(r0, edge + 0.02, rise), _polar(r1, edge + 0.02, rise), _polar(r1, edge - 0.02, rise)], thick)
	return skin(faces)


static func _polar(r: float, a: float, rise: Callable) -> Vector3:
	return Vector3(cos(a) * r, rise.call(r), sin(a) * r)


static func _slab(faces: PackedVector3Array, quad: Array, thick: float) -> void:
	var low := Vector3.DOWN * thick
	faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	for i in 4:
		var a: Vector3 = quad[i]
		var b: Vector3 = quad[(i + 1) % 4]
		faces.append_array([a, a + low, b + low, a, b + low, b])


# A downward warning above the centre, where the red stripes blend into the ore.
static func ore_warning() -> ArrayMesh:
	var paint := Palette.unshaded(Color.WHITE)
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	var colours := [Palette.CHARCOAL, Palette.SAND, Palette.HAZARD]
	for i in colours.size():
		var size := 1.0 - i * 0.19
		st.set_color(colours[i])
		for p in [Vector2(-1.0, 0.55), Vector2(1.0, 0.55), Vector2(0, -1.1)]:
			st.add_vertex(Vector3(p.x * size, p.y * size, 0.02 * i))
	st.set_color(Palette.CHARCOAL)
	for y in [0.05, -0.31]:
		var half := 0.19 if y > 0.0 else 0.08
		for p in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			st.add_vertex(Vector3(p.x * 0.08, y + p.y * half, 0.07))
	return st.commit()


static func rock(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 1.7
	mesh.radial_segments = 7
	mesh.rings = 4
	return mesh


# A band across a lane of half width `half` at `r`. `sweep` bends it into a chevron that points down the lane.
# `point` puts (how far along, how far to the side) on the surface the band lies on.
static func stripe(half: float, r: float, wide: float, sweep: float, parts: int, point: Callable) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for j in parts:
		var a := lerpf(-half, half, float(j) / parts)
		var b := lerpf(-half, half, float(j + 1) / parts)
		var near := [r + absf(a) * sweep, r + absf(b) * sweep]
		var quad := [point.call(near[0], a), point.call(near[1], b), point.call(near[1] + wide, b), point.call(near[0] + wide, a)]
		faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	return faces


# Stretches a unit rope between two points.
static func span(node: Node3D, a: Vector3, b: Vector3) -> void:
	var along := b - a
	var length := along.length()
	if length < 0.01:
		return
	var up := along / length
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	node.transform = Transform3D(Basis(side, up * length, side.cross(up)), (a + b) * 0.5)
