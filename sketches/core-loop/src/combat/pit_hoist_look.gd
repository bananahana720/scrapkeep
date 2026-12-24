extends RefCounted

# Meshes and paint for the Pit hoist. Plain shapes: riveted iron for what moves, timber for what stands.

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")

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


# The ramps' body and planks, at the values the park's shared material table gives ore rock and strut timber.
func spoil() -> StandardMaterial3D:
	return _surface("w2_basalt_strata", Color(1.14, 1.12, 1.08), 17.0, true)


func sleeper() -> StandardMaterial3D:
	return _surface("w2_timber_shoring", Color(1.12, 1.08, 1.04), 2.4, false)


# Worn cream paint: what the player can use.
func cream() -> StandardMaterial3D:
	return _plain("cream", Palette.LEDGER_CREAM.darkened(0.06), 0.0)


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


const PLANKS := 9
const SEAM := 0.05


# The planks of one eighth of the closed deck, butted so that every other board is jointed in the middle.
static func deck_leaf(inner: float, outer: float, thick: float, from: float, to: float, rise: Callable) -> ArrayMesh:
	var faces := PackedVector3Array()
	var wide := (outer - inner) / PLANKS
	for k in PLANKS:
		var r0 := inner + wide * k
		var r1 := r0 + wide - SEAM
		var middle := (from + to) * 0.5
		var boards := [[from, middle], [middle, to]] if k % 2 else [[from, to]]
		for board: Array in boards:
			var gap := SEAM * 0.5 / r0
			for j in 3:
				var a := lerpf(board[0] + gap, board[1] - gap, j / 3.0)
				var b := lerpf(board[0] + gap, board[1] - gap, (j + 1) / 3.0)
				_slab(faces, [_polar(r0, a, rise), _polar(r0, b, rise), _polar(r1, b, rise), _polar(r1, a, rise)], thick)
	return skin(faces)


# The dark sheet under a leaf's planks, so nothing below shows between them.
static func deck_bed(inner: float, outer: float, from: float, to: float, rise: Callable) -> ArrayMesh:
	var faces := PackedVector3Array()
	var under := Vector3.DOWN * 0.04
	for k in PLANKS:
		var r0 := lerpf(inner, outer, float(k) / PLANKS)
		var r1 := lerpf(inner, outer, float(k + 1) / PLANKS)
		for j in 3:
			var a := lerpf(from, to, j / 3.0)
			var b := lerpf(from, to, (j + 1) / 3.0)
			var quad := [_polar(r0, a, rise), _polar(r0, b, rise), _polar(r1, b, rise), _polar(r1, a, rise)].map(
				func(at: Vector3) -> Vector3: return at + under)
			faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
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
	# It stands in the air, so near the lens it would hide the ball: gone at 5 m, whole from 10 m on.
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = 5.0
	paint.distance_fade_max_distance = 10.0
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


# A broken piece of rock, `radius` across its widest: two rough rings and two points, every face flat.
static func shard(radius: float, turn: int) -> ArrayMesh:
	var rough := func(k: int) -> float: return 0.6 + 0.4 * absf(sin(float(k * 37 + turn * 11 + 3)))
	var top: Vector3 = Vector3.UP * radius * rough.call(10)
	var bottom: Vector3 = Vector3.DOWN * radius * rough.call(11)
	var high: Array[Vector3] = []
	var low: Array[Vector3] = []
	for k in 5:
		high.append(Vector3(0.8, 0.45, 0.0).rotated(Vector3.UP, TAU * k / 5.0) * radius * rough.call(k))
		low.append(Vector3(0.9, -0.4, 0.0).rotated(Vector3.UP, TAU * (k + 0.5) / 5.0) * radius * rough.call(k + 5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in 5:
		var n := (k + 1) % 5
		for face: Array in [[top, high[k], high[n]], [high[k], low[k], high[n]], [high[n], low[k], low[n]], [bottom, low[n], low[k]]]:
			# Godot shows the face whose corners run clockwise to the eye.
			var inward: bool = (face[1] - face[0]).cross(face[2] - face[0]).dot(face[0] + face[1] + face[2]) < 0.0
			for i in ([0, 1, 2] if inward else [0, 2, 1]):
				st.add_vertex(face[i])
	st.generate_normals()
	return st.commit()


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
