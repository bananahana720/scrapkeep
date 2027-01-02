extends RefCounted

# Meshes and paint for the Pit hoist. Plain shapes: riveted iron for what moves, timber for what stands.

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")

const SHEAVE_UP := 116.0
const ROPE_RADIUS := 0.16
# The rope over a hanging load runs up out of the picture.
const HANG_ROPE := 60.0
# The barrel of a sinker's bucket from its foot to its rim: how wide, how high.
const BUCKET := [Vector2(1.2, -0.9), Vector2(1.62, -0.45), Vector2(1.8, 0.35), Vector2(1.72, 1.15), Vector2(1.55, 1.75)]
const BUCKET_SIDES := 18
const BAIL_UP := 3.5
const PLATE_UP := 0.45
const PLATE_SIDES := 20
const PLATE_ROUND := 1.84
# A bucket breaks into this many pieces.
const STAVES := 6
const STAVE_SIDES := 3
const CAGE_SIDES := 8
const CAGE_BARS := 3.2
const CAGE_PITCH := 2.6

# The park's own stones, broken off the same rock as the walls.
const STONES := [
	"res://assets/models/rubble/w2_block_a_lod2.glb",
	"res://assets/models/rubble/w2_block_b_lod2.glb",
	"res://assets/models/rubble/w2_block_c_lod2.glb",
]

# The far shape of a stone: how often an octahedron is split, and how far its outline may then lie off the stone's. An
# octahedron that is not split is so much smaller than the stone that the heap under it shows, even from 1 km.
# A stone in a heap is up to 1.75 times as big and the engine does not know, so that is in the number.
const FAR_STONES := {1: 0.45}

static var _park_rock := Callable()
static var _stone_meshes := {}

var _paint := {}


# Who paints the park's rock: given a slot's name, it returns the paint. Without it the stones keep plain slag.
static func set_park_rock(paint: Callable) -> void:
	_park_rock = paint


static func reset_for_tests() -> void:
	_park_rock = Callable()
	_stone_meshes.clear()


func iron() -> StandardMaterial3D:
	return _plain("iron", Palette.RUST.lerp(Palette.CHARCOAL, 0.25), 0.4)


func bright_iron() -> StandardMaterial3D:
	return _plain("bright", Palette.AMBER, 0.2)


func dark_iron() -> StandardMaterial3D:
	return _plain("dark", Palette.CHARCOAL.lightened(0.12), 0.4)


func timber() -> StandardMaterial3D:
	return _plain("timber", Palette.SANDSTONE.darkened(0.28), 0.0)


# The heap under the stones: dry crushed rock in the brown of the stones, so the ramp is one heap.
func spoil() -> StandardMaterial3D:
	return _surface("w2_cinder_slag", Color(0.816, 0.675, 0.53), 5.0, true)


# The broken rock itself, on the ramps and in the falling loads.
func ore() -> Material:
	if _park_rock.is_valid():
		return _park_rock.call("world_rock_loose")
	var mat := _surface("w2_cinder_slag", Color(1.5, 1.5, 1.5), 3.0, false)
	mat.roughness = 0.9
	return mat


# The planks and logs: weathered, and well under the cream, so nothing on a ramp is as bright as what there is to hit.
func sleeper() -> StandardMaterial3D:
	return _surface("w2_timber_shoring", Color(0.56, 0.51, 0.47), 2.4, false)


# The skip's riveted sides. The mesh lays the picture itself, so its rust runs down the slope.
func skip_iron() -> StandardMaterial3D:
	var mat := _surface("w2_quarry_iron", Color(0.5, 0.43, 0.39), 1.0, false)
	mat.uv1_triplanar = false
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.metallic = 0.35
	return mat


# Cream paint on riveted plate, for what the player can use. The mesh lays it, so the seams run across the lane.
func painted_steel() -> StandardMaterial3D:
	return _steel("painted_steel", CREAM_ON_STEEL, false)


# The same paint on a beam that has no picture coordinates of its own.
func painted_beam() -> StandardMaterial3D:
	var mat := _steel("painted_beam", CREAM_ON_STEEL, true)
	# Slid so that a beam round its own middle gets the plate's riveted seam and the rust under it.
	mat.uv1_offset = Vector3(0.0, -0.25, 0.0)
	return mat


# The posts of a gate: the same plate under old dark paint, so only the cream says "hit this".
func gate_iron() -> StandardMaterial3D:
	return _steel("gate_iron", Color(0.34, 0.27, 0.24), true)


# The cage's roof in old yellow and its floor in red lead, on the same plate. Neither is as bright as the cream.
func cage_yellow() -> StandardMaterial3D:
	return _steel("cage_yellow", Color(1.2, 0.82, 0.36), true)


func cage_red() -> StandardMaterial3D:
	return _steel("cage_red", Color(0.72, 0.42, 0.32), true)


func _steel(key: String, tint: Color, wrapped: bool) -> StandardMaterial3D:
	if not _paint.has(key):
		var mat: StandardMaterial3D = skip_iron().duplicate()
		mat.resource_name = "pit_hoist_" + key
		mat.albedo_color = tint
		mat.metallic = 0.1
		mat.uv1_triplanar = wrapped
		mat.vertex_color_use_as_albedo = not wrapped
		if wrapped:
			mat.uv1_scale = Vector3.ONE / IRON_TILE
		_paint[key] = mat
	return _paint[key]


# Worn cream paint: what the player can use.
func cream() -> StandardMaterial3D:
	return _plain("cream", Palette.LEDGER_CREAM.darkened(0.06), 0.0)


# Cream that shows its own shape at night: the light that runs when a skip is struck.
static func lit_cream() -> StandardMaterial3D:
	var mat := Palette.unshaded(Palette.LEDGER_CREAM)
	mat.resource_name = "pit_hoist_lit_cream"
	return mat


func _surface(id: String, tint: Color, metres: float, world: bool) -> StandardMaterial3D:
	var key := id + ("_laid" if world else "")
	if _paint.has(key):
		return _paint[key]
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
	_paint[key] = mat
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


static func skin(faces: PackedVector3Array, sharp := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if sharp:
		st.set_smooth_group(-1)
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
static func warm_views() -> Array[Node3D]:
	var cue := view(ore_warning(), null)
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := new()
	return [cue, view(bucket(), look.skip_iron()), view(bucket_plates(), null), view(bucket_stave(), look.skip_iron()), view(hang_rope_mesh(), look.rope())]


# A sinker's bucket: a riveted iron barrel with three hoops and a bail, as deep as it is wide. Its middle is where a
# load of ore has its own.
static func bucket() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for row in BUCKET.size() - 1:
		for k in BUCKET_SIDES:
			var quad := [_round_bucket(row, k), _round_bucket(row, k + 1), _round_bucket(row + 1, k + 1), _round_bucket(row + 1, k)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				var turn: int = k + (1 if i in [1, 2] else 0)
				var share := float(row + (1 if i >= 2 else 0)) / (BUCKET.size() - 1)
				_corner(st, quad[i], Vector2(turn * 0.12, -share * 0.6), _rusted(turn % BUCKET_SIDES, 1.0 - share))
	st.set_smooth_group(-1)
	# Its bottom is scraped bright, or from below it looks like an open barrel.
	for k in BUCKET_SIDES:
		for at: Vector3 in [_round_bucket(0, k), _round_bucket(0, k + 1), Vector3(0.0, BUCKET[0].y, 0.0)]:
			_corner(st, at, BARE_IRON, WORN_TONE)
	for row: int in [1, 3, BUCKET.size() - 1]:
		var band := []
		for k in BUCKET_SIDES + 1:
			band.append(_round_bucket(row, k) * Vector3(1.03, 1.0, 1.03))
		_iron_beam(st, band, 0.14, 0.26, Vector3.UP, RIB_TONE if row < BUCKET.size() - 1 else WORN_TONE)
	var bail := []
	for k in 13:
		var turn := lerpf(PI, 0.0, k / 12.0)
		bail.append(Vector3(cos(turn) * BUCKET[-1].x * 1.08, BUCKET[-1].y - 0.2 + sin(turn) * (BAIL_UP + 0.3 - BUCKET[-1].y), 0.0))
	_iron_beam(st, bail, 0.22, 0.16, Vector3.BACK, WORN_TONE)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _round_bucket(row: int, k: int) -> Vector3:
	var turn := TAU * k / BUCKET_SIDES
	return Vector3(cos(turn) * BUCKET[row].x, BUCKET[row].y, sin(turn) * BUCKET[row].x)


# One of the pieces a bucket breaks into: a bent plate of its side, seen from both sides.
static func bucket_stave() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in BUCKET.size() - 1:
		for k in STAVE_SIDES:
			var quad := [_round_bucket(row, k), _round_bucket(row, k + 1), _round_bucket(row + 1, k + 1), _round_bucket(row + 1, k)]
			for i: int in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
				_corner(st, quad[i], BARE_IRON + Vector2(0.02 * i, 0.03 * row), WORN_TONE)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


# Cream targets painted round the bucket and under it: hit here.
static func bucket_plates() -> ArrayMesh:
	var paint := Palette.unshaded(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	for side in 5:
		for ring: Array in [[1.0, 0.0, Palette.CHARCOAL], [0.92, 0.58, Palette.LEDGER_CREAM], [0.34, 0.0, Palette.LEDGER_CREAM]]:
			st.set_color(ring[2])
			for k in PLATE_SIDES:
				var a := Vector2.from_angle(TAU * k / PLATE_SIDES)
				var b := Vector2.from_angle(TAU * (k + 1) / PLATE_SIDES)
				for p: Vector2 in [a * ring[0], b * ring[0], b * ring[1], a * ring[0], b * ring[1], a * ring[1]]:
					st.add_vertex(_on_bucket(side, p, 0.03 * (2.0 - ring[0])))
	return st.commit()


# The same target, flat and facing +Z, for what is no bucket.
static func flat_target() -> ArrayMesh:
	var paint := Palette.unshaded(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	for ring: Array in [[1.25, 0.0, Palette.CHARCOAL], [1.12, 0.68, Palette.LEDGER_CREAM], [0.4, 0.0, Palette.LEDGER_CREAM]]:
		st.set_color(ring[2])
		for k in PLATE_SIDES * 2:
			var a := Vector2.from_angle(PI * k / PLATE_SIDES)
			var b := Vector2.from_angle(PI * (k + 1) / PLATE_SIDES)
			for p: Vector2 in [a * ring[0], b * ring[0], b * ring[1], a * ring[0], b * ring[1], a * ring[1]]:
				st.add_vertex(Vector3(p.x, p.y, 0.04 * (2.0 - ring[0])))
	return st.commit()


# A point of a target, bent round the side of the bucket, or flat on its bottom for the fifth one.
static func _on_bucket(side: int, p: Vector2, off: float) -> Vector3:
	if side == 4:
		return Vector3(p.x, BUCKET[0].y - off, p.y)
	var turn := TAU * (side + 0.5) / 4.0 + p.x / PLATE_ROUND
	return Vector3(sin(turn) * (PLATE_ROUND + off), PLATE_UP + p.y, cos(turn) * (PLATE_ROUND + off))


static func hang_rope_mesh() -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = ROPE_RADIUS
	mesh.bottom_radius = ROPE_RADIUS
	mesh.height = HANG_ROPE
	mesh.radial_segments = 6
	mesh.rings = 0
	return mesh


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


# A thick arrow pointing down, its middle at the origin, 3.4 m tall.
static func arrow_down() -> ArrayMesh:
	var outline := [Vector2(-0.55, 1.7), Vector2(0.55, 1.7), Vector2(0.55, 0.0), Vector2(1.5, 0.0), Vector2(0.0, -1.7),
		Vector2(-1.5, 0.0), Vector2(-0.55, 0.0)]
	var faces := PackedVector3Array()
	for z in [-0.18, 0.18]:
		for tri: Array in [[0, 1, 2], [0, 2, 6], [3, 4, 5]]:
			for k: int in tri:
				faces.append(Vector3(outline[k].x, outline[k].y, z))
	for k in outline.size():
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % outline.size()]
		var quad := [Vector3(a.x, a.y, -0.18), Vector3(b.x, b.y, -0.18), Vector3(b.x, b.y, 0.18), Vector3(a.x, a.y, 0.18)]
		faces.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	return skin(faces, true)


# A cargo hook with its eye, 4 m tall, that turns to the lens and is gone right before it: this takes the harpoon.
static func hook_sign() -> ArrayMesh:
	var faces := PackedVector3Array()
	var spine := [Vector3(-0.5, 1.5, 0.0), Vector3(-0.5, 0.6, 0.0)]
	for k in 12:
		var turn := lerpf(PI, TAU + 0.6, k / 11.0)
		spine.append(Vector3(0.4 + 0.9 * cos(turn), -0.4 + 0.9 * sin(turn), 0.0))
	beam(faces, spine, 0.5, 0.3, Vector3.BACK)
	var eye := range(13).map(func(k: int) -> Vector3: return Vector3(-0.5 + 0.5 * sin(TAU * k / 12.0), 2.0 + 0.5 * cos(TAU * k / 12.0), 0.0))
	beam(faces, eye, 0.28, 0.3, Vector3.BACK)
	var mesh := skin(faces, true)
	var paint := lit_cream()
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = 4.0
	paint.distance_fade_max_distance = 8.0
	mesh.surface_set_material(0, paint)
	return mesh


# A low flat ring from `inner` to `outer`.
static func hoop(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 40
	mesh.ring_segments = 6
	return mesh


const ORE_SHAPES := 3
const PROP_SIDES := 9
const PROP_RINGS := 26
const PROP_BITE_UP := 3.5
const PROP_BITE := [0.0, 0.6, 0.85]
const PROP_SPLINTERS := [0, 9, 14]
const PROP_BOW := 3.0


# One of the timbers the cage hangs on, its head at 0 and its foot `long` below. `wear` 0 is whole. At 1 it is bitten
# half through and split, with splinters standing out. At 2 it hangs on a thread and bows away from the others.
# `out` is the way it bows.
static func prop(radius: float, long: float, wear: int, out: Vector3) -> ArrayMesh:
	var faces := PackedVector3Array()
	var rings := []
	for k in PROP_RINGS + 1:
		var up := long * k / PROP_RINGS
		var bite: float = PROP_BITE[wear] * maxf(0.0, 1.0 - absf(up - PROP_BITE_UP) / 2.6)
		var ring := []
		for j in PROP_SIDES:
			var way := out.rotated(Vector3.UP, TAU * j / PROP_SIDES)
			var rough := 0.75 + 0.25 * sin(j * 5.0 + k * 3.0)
			var deep: float = bite * (0.4 + 0.6 * maxf(0.0, way.dot(out))) * rough
			ring.append(way * radius * (1.0 - deep) + _bowed(out, up, long, wear) + Vector3.DOWN * (long - up))
		rings.append(ring)
	for k in PROP_RINGS:
		for j in PROP_SIDES:
			var n := (j + 1) % PROP_SIDES
			faces.append_array([rings[k][j], rings[k + 1][j], rings[k + 1][n], rings[k][j], rings[k + 1][n], rings[k][n]])
	for k: int in PROP_SPLINTERS[wear]:
		var way := out.rotated(Vector3.UP, sin(k * 4.1) * 1.3)
		var up := PROP_BITE_UP + (k % 5 - 2) * 0.8
		var root := way * radius * 0.7 + _bowed(out, up, long, wear) + Vector3.DOWN * (long - up)
		var side := way.cross(Vector3.UP) * 0.22
		var tip := root + way * (1.2 + 0.4 * (k % 3)) + Vector3.UP * (1.5 if k % 2 else -1.5)
		faces.append_array([root - side, root + side, tip, root - side + way * 0.2, root + side + way * 0.2, tip])
	return skin(faces, true)


static func _bowed(out: Vector3, up: float, long: float, wear: int) -> Vector3:
	return out * (PROP_BOW * (1.0 - absf(up - PROP_BITE_UP * 1.6) / (long - PROP_BITE_UP * 1.6)) if wear == 2 else 0.0) * clampf(up / 2.0, 0.0, 1.0)


# A stone of the park, `turn` picks which, its middle at 0 and reaching 1 out to the side.
static func stone(turn: int) -> Mesh:
	var path: String = STONES[posmod(turn, STONES.size())]
	if not _stone_meshes.has(path):
		_stone_meshes[path] = _unit_stone(path)
	return _stone_meshes[path]


static func _unit_stone(path: String) -> Mesh:
	var model: Node = load(path).instantiate()
	var found := model.find_children("*", "MeshInstance3D", true, false)
	var source: Mesh = found[0].mesh
	model.free()
	var bounds := source.get_aabb()
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] = (points[i] - bounds.get_center()) * 2.0 / maxf(bounds.size.x, bounds.size.z)
	arrays[Mesh.ARRAY_VERTEX] = points
	var far := {}
	for splits: int in FAR_STONES:
		far[FAR_STONES[splits]] = _outline(points, arrays[Mesh.ARRAY_NORMAL], splits)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], far)
	return mesh


# A ball of few triangles pulled out to the stone's outermost points, so a far stone keeps its outline and its paint.
static func _outline(points: PackedVector3Array, normals: PackedVector3Array, splits: int) -> PackedInt32Array:
	var faces: Array[PackedVector3Array] = []
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var tip := Vector3(x, 0.0, 0.0)
				var side := Vector3(0.0, y, 0.0)
				var end := Vector3(0.0, 0.0, z)
				faces.append(PackedVector3Array([tip, side, end] if x * y * z < 0.0 else [tip, end, side]))
	for n in splits:
		var finer: Array[PackedVector3Array] = []
		for f in faces:
			var a := (f[0] + f[1]).normalized()
			var b := (f[1] + f[2]).normalized()
			var c := (f[2] + f[0]).normalized()
			finer.append_array([PackedVector3Array([f[0], a, c]), PackedVector3Array([a, f[1], b]),
				PackedVector3Array([c, b, f[2]]), PackedVector3Array([a, b, c])])
		faces = finer
	var found := {}
	var out := PackedInt32Array()
	for f in faces:
		var corners := PackedInt32Array()
		for way in f:
			if not found.has(way):
				found[way] = _outermost(points, normals, way)
			corners.append_array([found[way]])
		if points[corners[0]] != points[corners[1]] and points[corners[1]] != points[corners[2]] and points[corners[2]] != points[corners[0]]:
			out.append_array(corners)
	return out


# Of the corners that share the outermost point, the one whose face looks most that way.
static func _outermost(points: PackedVector3Array, normals: PackedVector3Array, way: Vector3) -> int:
	var best := 0
	var far := -INF
	for i in points.size():
		var reach := points[i].dot(way) + normals[i].dot(way) * 0.001
		if reach > far:
			far = reach
			best = i
	return best


# One loose stone of `radius`.
func loose_stone(radius: float, turn: int) -> MeshInstance3D:
	var node := view(stone(turn), ore())
	node.scale = Vector3.ONE * radius
	return node


# Stones lying at `places`, each its own size and turn. Three shapes, so a whole heap is three draws.
static func stones(places: Array[Transform3D], mat: Material) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for shape in ORE_SHAPES:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = stone(shape)
		many.instance_count = (places.size() + ORE_SHAPES - 1 - shape) / ORE_SHAPES
		for k in many.instance_count:
			var n := k * ORE_SHAPES + shape
			many.set_instance_transform(k, places[n])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = mat
		out.append(node)
	return out


# A squared beam through `spine`, `wide` across and `thick` deep, with its ends closed. `up` is the way its top faces.
static func beam(faces: PackedVector3Array, spine: Array, wide: float, thick: float, up: Vector3) -> void:
	var rings := []
	for k in spine.size():
		var along: Vector3 = (spine[mini(k + 1, spine.size() - 1)] - spine[maxi(k - 1, 0)]).normalized()
		var side := along.cross(up).normalized() * wide * 0.5
		var lift := side.cross(along).normalized() * thick * 0.5
		var at: Vector3 = spine[k]
		rings.append([at - side + lift, at + side + lift, at + side - lift, at - side - lift])
	for k in rings.size() - 1:
		for i in 4:
			var j := (i + 1) % 4
			faces.append_array([rings[k][i], rings[k][j], rings[k + 1][j], rings[k][i], rings[k + 1][j], rings[k + 1][i]])
	for ring: Array in [rings[0], rings[-1]]:
		faces.append_array([ring[0], ring[1], ring[2], ring[0], ring[2], ring[3]])


const IRON_TILE := 6.0
const CREAM_ON_STEEL := Color(1.4, 1.36, 1.18)
const RIM_TONE := Color(0.72, 0.6, 0.48)
const IRON_ROWS := 6
const RIB_EVERY := 2.8
const RIB_WIDE := 0.5
const RIB_THICK := 0.36
const RIVET_GAP := 0.85
const RIVET := 0.13
const BARE_IRON := Vector2(0.3, 0.45)
const RIB_TONE := Color(0.74, 0.7, 0.68)
const WORN_TONE := Color(1.6, 1.55, 1.5)
const RUST_TONE := Color(0.95, 0.52, 0.3)
const FOOT_TONE := Color(0.5, 0.44, 0.4)


# One riveted side of a skip. `edge` and `foot` are the points along its top and along the ground: plates between
# them, ribs down it, a rail along the top with its edge worn bright, and rust where water runs off the rail.
static func skip_side(edge: Array, foot: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var long := 0.0
	var next_rib := 0.4
	var up := _off_side(edge, foot)
	for k in edge.size() - 1:
		var step: float = edge[k].distance_to(edge[k + 1])
		for j in IRON_ROWS:
			var corners := []
			for at: Array in [[k, j], [k + 1, j], [k + 1, j + 1], [k, j + 1]]:
				var share := float(at[1]) / IRON_ROWS
				var top: Vector3 = edge[at[0]]
				var low: Vector3 = foot[at[0]]
				var uv := Vector2(long + (step if at[0] > k else 0.0), top.distance_to(low) * share) / IRON_TILE
				corners.append([top.lerp(low, share), uv, _rusted(at[0], share)])
			for i in [0, 1, 2, 0, 2, 3]:
				_corner(st, corners[i][0], corners[i][1], corners[i][2])
		if long + step >= next_rib:
			var share := (next_rib - long) / step
			_rib(st, edge[k].lerp(edge[k + 1], share), foot[k].lerp(foot[k + 1], share), (edge[k + 1] - edge[k]).normalized(), up)
			next_rib += RIB_EVERY
		long += step
	_iron_beam(st, edge, 0.5, 0.3, up, RIB_TONE)
	_iron_beam(st, edge.map(func(at: Vector3) -> Vector3: return at + up * 0.14), 0.16, 0.06, up, WORN_TONE)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


# The floor of a skip: painted plate, its seams across `along`, rubbed down to the metal and rusty round its rim.
static func painted_floor(faces: PackedVector3Array, along: Vector3) -> ArrayMesh:
	var uses := {}
	for i in range(0, faces.size(), 3):
		for k in 3:
			var line := _line(faces[i + k], faces[i + (k + 1) % 3])
			uses[line] = uses.get(line, 0) + 1
	var rim := {}
	for line: Array in uses:
		if uses[line] == 1:
			rim[line[0]] = true
			rim[line[1]] = true
	var side := along.cross(Vector3.UP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for at in faces:
		_corner(st, at, Vector2(at.dot(side), -at.dot(along)) / IRON_TILE, RIM_TONE if rim.has(at.snappedf(0.01)) else Color.WHITE)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _line(a: Vector3, b: Vector3) -> Array:
	var ends := [a.snappedf(0.01), b.snappedf(0.01)]
	ends.sort()
	return ends


# The upright plates that close a skip's ends.
static func skip_end(faces: PackedVector3Array, side: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for at in faces:
		_corner(st, at, Vector2(at.dot(side), -at.y) / IRON_TILE, Color.WHITE)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _corner(st: SurfaceTool, at: Vector3, uv: Vector2, tone: Color) -> void:
	st.set_uv(uv)
	st.set_color(tone)
	st.add_vertex(at)


# The way a side faces, away from the ground under it.
static func _off_side(edge: Array, foot: Array) -> Vector3:
	var middle := edge.size() / 2
	var up: Vector3 = (edge[-1] - edge[0]).cross(foot[middle] - edge[middle]).normalized()
	return up if up.y > 0.0 else -up


# Rust starts at the rail and runs down, further in some places than in others. The foot is dark with dirt.
static func _rusted(k: int, share: float) -> Color:
	var runs := 0.2 + 0.75 * absf(sin(k * 2.7 + 0.6))
	var rust := clampf(1.0 - share / runs, 0.0, 1.0) * (0.45 + 0.55 * absf(sin(k * 1.9)))
	return Color.WHITE.lerp(RUST_TONE, rust).lerp(FOOT_TONE, smoothstep(0.65, 1.0, share))


static func _rib(st: SurfaceTool, top: Vector3, low: Vector3, along: Vector3, up: Vector3) -> void:
	_iron_beam(st, [top, low], RIB_WIDE, RIB_THICK, up, RIB_TONE)
	_iron_beam(st, [top + up * RIB_THICK * 0.5, low + up * RIB_THICK * 0.5], 0.1, 0.05, up, WORN_TONE)
	var count := int(top.distance_to(low) / RIVET_GAP)
	for k in count:
		for hand in [-1.0, 1.0]:
			var at: Vector3 = top.lerp(low, (k + 0.5) / count) + along * RIB_WIDE * 0.95 * hand
			for i in 6:
				var a := along.rotated(up, TAU * i / 6.0) * RIVET
				var b := along.rotated(up, TAU * (i + 1) / 6.0) * RIVET
				for point: Vector3 in [at + a, at + b, at + up * RIVET * 0.8]:
					_corner(st, point, BARE_IRON, RIB_TONE)


static func _iron_beam(st: SurfaceTool, spine: Array, wide: float, thick: float, up: Vector3, tone: Color) -> void:
	var faces := PackedVector3Array()
	beam(faces, spine, wide, thick, up)
	for k in faces.size():
		# A sliver of the bare plate, so the paint has a direction to lie in.
		_corner(st, faces[k], BARE_IRON + Vector2(0.02 * (k % 3), 0.02 * (k % 2)), tone)


# The top of a hoist cage: a pitched iron roof on a hoop, bars below it and four corner rods down to the floor.
static func cage_frame(radius: float, tall: float) -> ArrayMesh:
	var faces := PackedVector3Array()
	var ring := func(k: float, out: float, up: float) -> Vector3: return Vector3(cos(TAU * k / CAGE_SIDES) * out, up, sin(TAU * k / CAGE_SIDES) * out)
	for hoop: float in [tall - 0.3, tall - CAGE_BARS]:
		var spine := []
		for k in CAGE_SIDES + 1:
			spine.append(ring.call(k, radius, hoop))
		beam(faces, spine, 0.16, 0.5, Vector3.UP)
	for k in CAGE_SIDES * 2:
		var foot := 0.0 if k % 4 == 0 else tall - CAGE_BARS
		var out := radius * (1.0 if k % 2 == 0 else cos(PI / CAGE_SIDES))
		beam(faces, [ring.call(k * 0.5, out, foot), ring.call(k * 0.5, out, tall)], 0.2, 0.2, Vector3.RIGHT)
	return skin(faces, true)


# The roof's sheets fall from a hub to eaves that stand out past the bars.
static func cage_roof(radius: float) -> ArrayMesh:
	var faces := PackedVector3Array()
	for k in CAGE_SIDES:
		var a := Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, -TAU * k / CAGE_SIDES)
		var b := Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, -TAU * (k + 1) / CAGE_SIDES)
		var top := Vector3.UP * CAGE_PITCH
		var drip := Vector3.DOWN * 0.35
		faces.append_array([a.lerp(top, 0.86), b.lerp(top, 0.86), b, a.lerp(top, 0.86), b, a])
		faces.append_array([a, b, b + drip, a, b + drip, a + drip])
	return skin(faces, true)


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
