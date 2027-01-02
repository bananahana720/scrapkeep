extends Node3D

# The stone the Warden drops: granite off the mountain's keel in a hemp net, hung on an iron eye. Its shadow grows on the
# ground from the first moment. The stone comes down on its line, hangs there within a player's reach with cream targets on
# it, is let go and breaks into pieces that lie there and sink. Shot while it hangs it breaks up there.
# It is only drawn. The ring on the ground decides who is hit, and a ball rolls through the pieces.

const HungLoad := preload("res://src/combat/hung_load.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Rock := preload("res://assets/shaders/ballast_rock.gdshader")
const Scan := preload("res://assets/shaders/island_scan.gdshader")
const SKIN := "res://assets/textures/pbr/%s_%s.png"
const RADIUS := 2.4
# What is no larger than this thins as if it were: a cloud of bits before the lens is one thing.
const SMALL_M := 4.0
const DROP_M := HungLoad.FROM_M
# The bucket's cream targets fit round the stone at this scale.
const TARGETS := 1.45
const SHADE_M := Vector2(3.6, 6.4)
const SHADE_ALPHA := Vector2(0.8, 0.95)
const WEIGHT := 24.0
# Each piece: its size, which way it goes from the ball's own way, how fast, and how hard it is thrown up. They fly on
# ahead of a fast ball, or nobody would see them lie there. None goes straight on, where the ball rolls.
const PIECES := [[1.2, 38.0, 20.0, 7.0], [1.0, -34.0, 24.0, 8.0], [1.3, 70.0, 11.0, 5.5], [0.9, -66.0, 14.0, 6.5], [0.7, 24.0, 32.0, 9.0]]
const LIE_S := 2.0
const SINK_S := 0.6

var _whole: Node3D
var _line_shape := Look.hang_rope_mesh()
var _shade := Decal.new()
var _pieces: Array[Node3D] = []
var _flights: Array[Dictionary] = []
var _spot := Vector3.ZERO
var _way := Vector3.BACK
# A stone and its net are cut once, however many of them hang in a park.
static var _shapes := {}

var _age := INF
var _warn := 0.0
var _broken := -1.0
var _from := Vector3.ZERO


static func reset_for_tests() -> void:
	_shapes.clear()


func _init() -> void:
	name = "Ballast"
	_whole = netted()
	add_child(_whole)
	var targets := Look.view(Look.bucket_plates(), null)
	targets.scale = Vector3.ONE * TARGETS
	_whole.add_child(targets)
	# They come down with the stone, so they thin before the lens with it.
	LoosePaint.wear_view(targets, RADIUS * 2.0)
	# While it falls it has one shadow, the one that lies where it lands. The sun's would lie far off to the side.
	for part: GeometryInstance3D in _whole.get_children():
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bits := granite()
	for i in PIECES.size():
		var piece := Node3D.new()
		_part(piece, _boulder(20 + i, 14, PIECES[i][0]), bits)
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


# The stone in its net, with the eye it hangs on, and a cord up to `hangs` metres over its middle.
# `cords` is what its net is made of, hemp if nothing else is given.
static func netted(hangs := 0.0, cords: Material = null) -> Node3D:
	var whole := Node3D.new()
	_part(whole, _boulder(3, 22, RADIUS), granite(RADIUS * 2.0))
	_part(whole, _net(3, 22), cords if cords != null else scanned("w1_mooring_rope", 0.0, RADIUS * 2.0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.72
	ring.rings = 20
	ring.ring_segments = 8
	var eye := _part(whole, ring, scanned("nb3_w2_quarry_iron", 0.7, RADIUS * 2.0))
	eye.position = Vector3.UP * (RADIUS + 0.5)
	eye.rotation.x = PI * 0.5
	if hangs > 0.0:
		var cord := CylinderMesh.new()
		cord.top_radius = 0.1
		cord.bottom_radius = 0.1
		cord.height = hangs - RADIUS
		_part(whole, cord, scanned("w1_mooring_rope", 0.0, RADIUS * 2.0)).position.y = RADIUS + cord.height * 0.5
	return whole


func fall(spot: Vector3, way: Vector3, warn: float) -> void:
	_spot = spot
	_way = way
	_warn = warn
	_age = 0.0
	_broken = -1.0
	_hide()
	_whole.visible = true
	_shade.visible = true
	if not _whole.has_node("Rope"):
		var rope := Look.view(_line_shape, scanned("w1_mooring_rope", 0.0))
		rope.name = "Rope"
		_whole.add_child(rope)
	_whole.rotation = Vector3.ZERO
	advance(0.0)
	_whole.reset_physics_interpolation()
	_shade.reset_physics_interpolation()


# Where the stone hangs while a shot can reach it, or INF.
func hangs_at() -> Vector3:
	return _whole.global_position if _age < _warn else Vector3.INF


# The blow it falls for does not come.
func call_back() -> void:
	if _age < _warn:
		_age = INF
		_hide()


# Where it lands it breaks, and each piece flies to a place of its own on the ground. One that is shot breaks where it hangs.
func shatter(terrain, in_the_air := false) -> void:
	_from = _whole.global_position if in_the_air else _spot + Vector3.UP * 1.2
	var high := maxf(0.0, _from.y - _spot.y - 1.2)
	HungLoad.free_rope(_whole)
	_age = INF
	_broken = 0.0
	_hide()
	_flights.clear()
	for i in _pieces.size():
		var row: Array = PIECES[i]
		var push := _way.rotated(Vector3.UP, deg_to_rad(row[1])) * float(row[2])
		var seconds: float = 2.0 * row[3] / WEIGHT + sqrt(2.0 * high / WEIGHT)
		var end := _spot + push * seconds
		end.y = terrain.height(end.x, end.z) + float(row[0]) * 0.5
		_flights.append({"push": push, "up": row[3], "seconds": seconds, "end": end})
		_pieces[i].visible = true
		_pieces[i].rotation = Vector3(i, 2.0 * i, 0.0)
	advance(0.0)
	for piece in _pieces:
		piece.reset_physics_interpolation()


func advance(delta: float) -> void:
	if _broken >= 0.0:
		_scatter(delta)
	if _age == INF:
		return
	_age += delta
	var t := minf(_age / _warn, 1.0)
	HungLoad.pose(_whole, _spot + Vector3.UP * RADIUS * 0.8, t, RADIUS + 0.9)
	if t >= HungLoad.LETS_GO:
		HungLoad.free_rope(_whole)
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
		piece.global_position = _from.lerp(row.end, t) + Vector3.UP * (4.0 * t * (1.0 - t) * row.up * row.seconds * 0.25)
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


# A piece of a broken stone, `size` metres to its corners.
static func chip(kind: int, size: float) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = _boulder(20 + kind, 14, size)
	view.material_override = granite(size * 2.0)
	return view


static func granite(size := SMALL_M) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Rock
	LoosePaint.own(look, LoosePaint.clearance(size))
	return look


static func scanned(skin: String, metal: float, size := SMALL_M) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = Scan
	LoosePaint.own(look, LoosePaint.clearance(size))
	look.set_shader_parameter("metal", metal)
	look.set_shader_parameter("pigment", load(SKIN % [skin, "albedo"]))
	look.set_shader_parameter("relief", load(SKIN % [skin, "normal"]))
	look.set_shader_parameter("grain", load(SKIN % [skin, "roughness"]))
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


static func _boulder(seed_at: int, count: int, size: float) -> ArrayMesh:
	var key := [seed_at, count, size]
	if not _shapes.has(key):
		_shapes[key] = _mesh_of(_cut_boulder(_planes(seed_at, count), size))
	return _shapes[key]


static func _cut_boulder(planes: Array[Plane], size: float) -> Array:
	var corners := Geometry3D.compute_convex_mesh_points(planes)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for plane in planes:
		var middle := plane.normal * plane.d
		var side := plane.normal.cross(Vector3.UP if absf(plane.normal.y) < 0.9 else Vector3.RIGHT).normalized()
		var over := plane.normal.cross(side)
		var rim: Array[Vector3] = []
		for corner in corners:
			if absf(plane.distance_to(corner)) < 0.002:
				rim.append(corner)
		rim.sort_custom(func(p: Vector3, q: Vector3) -> bool:
			return atan2((p - middle).dot(over), (p - middle).dot(side)) > atan2((q - middle).dot(over), (q - middle).dot(side)))
		for i in range(1, rim.size() - 1):
			for corner: Vector3 in [rim[0], rim[i], rim[i + 1]]:
				tool.add_vertex(corner * size)
	tool.generate_normals()
	return tool.commit_to_arrays()


static func _mesh_of(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# The stones of a park ahead of it: cut_all() on a worker, keep() on the main thread, where meshes are made.
static func cut_all(out: Dictionary) -> void:
	out[[3, 22, RADIUS]] = _cut_boulder(_planes(3, 22), RADIUS)
	out[[3, 22]] = _knot_net(_planes(3, 22))
	for i in PIECES.size():
		out[[20 + i, 14, PIECES[i][0]]] = _cut_boulder(_planes(20 + i, 14), PIECES[i][0])


static func keep(cut: Dictionary) -> void:
	for key: Array in cut:
		if not _shapes.has(key):
			_shapes[key] = _mesh_of(cut[key])


# Cords round the stone: five from pole to pole and three across, each lying on the stone.
static func _net(seed_at: int, count: int) -> ArrayMesh:
	var key := [seed_at, count]
	if not _shapes.has(key):
		_shapes[key] = _mesh_of(_knot_net(_planes(seed_at, count)))
	return _shapes[key]


static func _knot_net(planes: Array[Plane]) -> Array:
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
	return tool.commit_to_arrays()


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
