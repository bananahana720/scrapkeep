extends Node3D

# The stone the Warden drops: granite off the mountain's keel in a hemp net, hung on an iron eye. Its shadow grows on the
# ground from the first moment, the stone follows, slow at first, and breaks into pieces that lie there and sink.
# It is only drawn. The ring on the ground decides who is hit, and a ball rolls through the pieces.

const Rock := preload("res://assets/shaders/ballast_rock.gdshader")
const SKIN := "res://assets/textures/pbr/%s_%s.png"
const RADIUS := 2.9
const DROP_M := 30.0
const SHADE_M := Vector2(2.6, 7.6)
const SHADE_ALPHA := Vector2(0.3, 0.86)
const LENS_M := Vector2(4, 7)
const WEIGHT := 24.0
# Each piece: its size, which way it goes from the ball's own way, how fast, and how hard it is thrown up.
# None goes straight on, where the ball rolls.
const PIECES := [[1.35, 58.0, 9.0, 6.5], [1.15, -64.0, 10.0, 7.5], [1.5, 104.0, 7.5, 5.0], [1.0, -112.0, 8.5, 6.0], [0.85, 34.0, 15.0, 8.5]]
const LIE_S := 2.0
const SINK_S := 0.6

var _whole := Node3D.new()
var _shade := Decal.new()
var _pieces: Array[Node3D] = []
var _flights: Array[Dictionary] = []
var _spot := Vector3.ZERO
var _way := Vector3.BACK
var _age := INF
var _warn := 0.0
var _broken := -1.0


func _init() -> void:
	name = "Ballast"
	var rock := ShaderMaterial.new()
	rock.shader = Rock
	var planes := _planes(3, 15)
	_part(_whole, _boulder(planes, RADIUS), rock)
	_part(_whole, _net(planes), _scan("w1_mooring_rope"))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.72
	ring.rings = 20
	ring.ring_segments = 8
	var eye := _part(_whole, ring, _scan("nb3_w2_quarry_iron"))
	eye.position = Vector3.UP * (RADIUS + 0.5)
	eye.rotation.x = PI * 0.5
	add_child(_whole)
	for i in PIECES.size():
		var piece := Node3D.new()
		_part(piece, _boulder(_planes(20 + i, 11), PIECES[i][0]), rock)
		add_child(piece)
		_pieces.append(piece)
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	_shade.texture_albedo = soft
	add_child(_shade)
	_hide()


func fall(spot: Vector3, way: Vector3, warn: float) -> void:
	_spot = spot
	_way = way
	_warn = warn
	_age = 0.0
	_broken = -1.0
	_hide()
	_whole.visible = true
	_shade.visible = true
	_whole.rotation = Vector3.ZERO
	advance(0.0)


# The blow it falls for does not come.
func call_back() -> void:
	if _age < _warn:
		_age = INF
		_hide()


# Where it lands it breaks, and each piece flies to a place of its own on the ground.
func shatter(terrain) -> void:
	_age = INF
	_broken = 0.0
	_hide()
	_flights.clear()
	for i in _pieces.size():
		var row: Array = PIECES[i]
		var push := _way.rotated(Vector3.UP, deg_to_rad(row[1])) * float(row[2])
		var seconds: float = 2.0 * row[3] / WEIGHT
		var end := _spot + push * seconds
		end.y = terrain.height(end.x, end.z) + float(row[0]) * 0.5
		_flights.append({"push": push, "up": row[3], "seconds": seconds, "end": end})
		_pieces[i].visible = true
		_pieces[i].rotation = Vector3(i, 2.0 * i, 0.0)
	advance(0.0)


func advance(delta: float) -> void:
	if _broken >= 0.0:
		_scatter(delta)
	if _age == INF:
		return
	_age += delta
	var t := minf(_age / _warn, 1.0)
	_whole.global_position = _spot + Vector3.UP * (RADIUS * 0.8 + DROP_M * (1.0 - t * t))
	_whole.rotation = Vector3(0.5 * t, 0.9 * t, 0.2)
	var wide := lerpf(SHADE_M.x, SHADE_M.y, t)
	_shade.size = Vector3(wide, 6.0, wide)
	_shade.global_position = _spot
	_shade.modulate = Color(0.03, 0.035, 0.05, lerpf(SHADE_ALPHA.x, SHADE_ALPHA.y, t))


func _scatter(delta: float) -> void:
	_broken += delta
	var left := false
	for i in _pieces.size():
		var row := _flights[i]
		var piece := _pieces[i]
		var t := minf(_broken / row.seconds, 1.0)
		var from := _spot + Vector3.UP * 1.2
		piece.global_position = from.lerp(row.end, t) + Vector3.UP * (4.0 * t * (1.0 - t) * row.up * row.seconds * 0.25)
		if t < 1.0:
			piece.rotate(row.push.normalized().cross(Vector3.DOWN), 7.0 * delta)
		var sunk: float = clampf((_broken - row.seconds - LIE_S) / SINK_S, 0.0, 1.0)
		piece.global_position.y -= sunk * sunk * float(PIECES[i][0]) * 1.8
		piece.visible = sunk < 1.0
		left = left or sunk < 1.0
	if not left:
		_broken = -1.0


func _hide() -> void:
	for part: Node3D in [_whole, _shade] + _pieces:
		part.visible = false


static func _part(parent: Node3D, shape: Mesh, look: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = shape
	view.material_override = look
	parent.add_child(view)
	return view


static func _scan(skin: String) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_texture = load(SKIN % [skin, "albedo"])
	look.normal_enabled = true
	look.normal_texture = load(SKIN % [skin, "normal"])
	look.roughness_texture = load(SKIN % [skin, "roughness"])
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	look.distance_fade_min_distance = LENS_M.x
	look.distance_fade_max_distance = LENS_M.y
	return look


# A broken stone is what is left between a handful of flat faces.
static func _planes(seed_at: int, count: int) -> Array[Plane]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_at
	var out: Array[Plane] = []
	for i in count:
		# Spread evenly over the ball and then shaken, so that no side stays open.
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var turn := i * 2.39996 + rng.randf_range(-0.35, 0.35)
		var way := Vector3(cos(turn) * sqrt(1.0 - y * y), y + rng.randf_range(-0.15, 0.15), sin(turn) * sqrt(1.0 - y * y)).normalized()
		out.append(Plane(way, rng.randf_range(0.72, 0.95)))
	return out


static func _skin_at(planes: Array[Plane], way: Vector3) -> float:
	var out := 1.12
	for plane in planes:
		var facing := plane.normal.dot(way)
		if facing > 0.05:
			out = minf(out, plane.d / facing)
	return out


static func _boulder(planes: Array[Plane], size: float) -> ArrayMesh:
	var round_one := SphereMesh.new()
	round_one.radius = 1.0
	round_one.height = 2.0
	round_one.radial_segments = 28
	round_one.rings = 16
	var from := round_one.get_mesh_arrays()
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i: int in from[Mesh.ARRAY_INDEX]:
		var way := points[i].normalized()
		tool.add_vertex(way * _skin_at(planes, way) * size)
	tool.generate_normals()
	return tool.commit()


# Cords round the stone: five from pole to pole and three across, each lying on the stone.
static func _net(planes: Array[Plane]) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var side := Vector3.RIGHT.rotated(Vector3.UP, PI * i / 5.0)
		_cord(tool, planes, func(turn: float) -> Vector3: return Vector3.UP * cos(turn) + side * sin(turn))
	for low: float in [-0.6, 0.0, 0.6]:
		_cord(tool, planes, func(turn: float) -> Vector3: return Vector3(cos(turn) * cos(low), sin(low), sin(turn) * cos(low)))
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


static func _cord(tool: SurfaceTool, planes: Array[Plane], way_at: Callable) -> void:
	const STEPS := 44
	const SIDES := 6
	const THICK := 0.13
	var rings := []
	for k in STEPS + 1:
		var way: Vector3 = way_at.call(TAU * k / STEPS)
		var ahead: Vector3 = way_at.call(TAU * (k + 1) / STEPS)
		var across := way.cross(ahead).normalized()
		var middle := way * (_skin_at(planes, way) * RADIUS + THICK * 0.5)
		var ring := []
		for i in SIDES + 1:
			ring.append([middle + (way * cos(TAU * i / SIDES) + across * sin(TAU * i / SIDES)) * THICK, Vector2(float(i) / SIDES, k * 0.5)])
		rings.append(ring)
	for k in STEPS:
		for i in SIDES:
			var a: Array = rings[k][i]
			var b: Array = rings[k][i + 1]
			var c: Array = rings[k + 1][i + 1]
			var d: Array = rings[k + 1][i]
			for corner: Array in [a, b, c, a, c, d]:
				tool.set_uv(corner[1])
				tool.add_vertex(corner[0])
