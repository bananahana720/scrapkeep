extends RefCounted
## Squared timbers, all in one mesh. The grain runs along each piece however it leans, no two pieces are cut from
## the same place, and both ends show the rings. Only a picture: nothing here is solid.

const ThrowLook := preload("res://src/world/throw_look.gd")

const RINGS := "res://assets/textures/camp/story/oak_end_grain.png"
## The scanned timber covers this many metres.
const TILE_M := 3.0
const STEP_M := 1.3
const CHAMFER := 0.05
## Mud and splashed water, thickest at the ground.
const DIRT := Color(0.42, 0.38, 0.35)

## Up to `dirt_m` over `ground_y` a piece is dirty. 0: nowhere.
var ground_y := 0.0
var dirt_m := 0.0

var _wood := SurfaceTool.new()
var _ends := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func _init(key: int) -> void:
	_rng.seed = key
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ends.begin(Mesh.PRIMITIVE_TRIANGLES)


## A timber from `a` to `b`, `wide` across towards `side` and `deep` the other way.
func beam(a: Vector3, b: Vector3, wide: float, deep: float, side: Vector3) -> void:
	var way := (b - a).normalized()
	var x := (side - way * side.dot(way)).normalized() * wide * 0.5
	var y := way.cross(x).normalized() * deep * 0.5
	var ring := _outline(wide, deep)
	var tone := Color.WHITE * _rng.randf_range(0.84, 1.12)
	var cut := Vector2(_rng.randf(), _rng.randf())
	var long := a.distance_to(b)
	var steps := maxi(1, ceili(long / STEP_M))
	for i in steps:
		var from := a + way * long * i / steps
		var to := a + way * long * (i + 1) / steps
		var across := 0.0
		for k in ring.size():
			var p := x * ring[k].x + y * ring[k].y
			var q := x * ring[(k + 1) % ring.size()].x + y * ring[(k + 1) % ring.size()].y
			var out := way.cross(q - p).normalized()
			if out.dot(p + q) < 0.0:
				out = -out
			var next := across + p.distance_to(q)
			# The saw's edges are rubbed light.
			var shade := tone * (1.0 if k % 2 == 0 else 1.25)
			var four := [from + p, from + q, to + q, to + p]
			var uv := [Vector2(across, long * i / steps), Vector2(next, long * i / steps), Vector2(next, long * (i + 1) / steps), Vector2(across, long * (i + 1) / steps)]
			_face(_wood, four, uv.map(func(m: Vector2) -> Vector2: return m / TILE_M + cut), out, shade)
			across = next
	for end: Array in [[a, -way], [b, way]]:
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			var three := [end[0], end[0] + x * p.x + y * p.y, end[0] + x * q.x + y * q.y]
			_face(_ends, three, [Vector2(0.5, 0.5), Vector2(0.5, 0.5) + p * 0.42, Vector2(0.5, 0.5) + q * 0.42], end[1], tone)


## Everything sawn so far. `more` is a mesh whose surfaces come along, such as the iron that holds it.
func mesh(look: ThrowLook, more: ArrayMesh = null) -> ArrayMesh:
	var out := more if more != null else ArrayMesh.new()
	var paint := paints(look)
	for part: Array in [[_wood, paint[0]], [_ends, paint[1]]]:
		part[0].generate_tangents()
		part[0].commit(out)
		out.surface_set_material(out.get_surface_count() - 1, part[1])
	return out


## The long sides, then the sawn ends.
static func paints(look: ThrowLook) -> Array[StandardMaterial3D]:
	var wood := look.post().duplicate() as StandardMaterial3D
	wood.resource_name = "sawn_timber"
	wood.uv1_triplanar = false
	wood.uv1_scale = Vector3.ONE
	var ends := wood.duplicate() as StandardMaterial3D
	ends.resource_name = "sawn_ends"
	ends.albedo_texture = load(RINGS) if ResourceLoader.exists(RINGS) else null
	ends.normal_enabled = false
	ends.normal_texture = null
	ends.roughness_texture = null
	return [wood, ends]


# Half widths round the piece: a long side, then the cut corner after it, and so on.
static func _outline(wide: float, deep: float) -> Array[Vector2]:
	var u := 1.0 - 2.0 * CHAMFER / wide
	var v := 1.0 - 2.0 * CHAMFER / deep
	return [Vector2(-u, -1), Vector2(u, -1), Vector2(1, -v), Vector2(1, v), Vector2(u, 1), Vector2(-u, 1), Vector2(-1, v), Vector2(-1, -v)]


# Godot shows the face whose corners run clockwise to the eye.
func _face(st: SurfaceTool, p: Array, uv: Array, n: Vector3, tone: Color) -> void:
	var turned: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0
	for three: Array in ([[0, 1, 2]] if p.size() == 3 else [[0, 1, 2], [0, 2, 3]]):
		for i: int in ([three[0], three[2], three[1]] if turned else three):
			st.set_normal(n)
			st.set_uv(uv[i])
			st.set_color(_soiled(p[i], tone))
			st.add_vertex(p[i])


func _soiled(at: Vector3, tone: Color) -> Color:
	if dirt_m <= 0.0:
		return tone
	return tone * DIRT.lerp(Color.WHITE, smoothstep(0.0, dirt_m, at.y - ground_y))
