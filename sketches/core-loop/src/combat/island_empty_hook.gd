extends Node3D

# What he shows once, when no stone climbs to him any more: where his stones came down, the hook they hung on comes down
# with the bare net. It stops hard, swings, he shakes it, a little grit runs out, and he hauls it up again. No ring on the
# ground: nothing falls, and a ball rolls under it. It is only drawn.

const Ballast := preload("res://src/combat/island_ballast.gd")

const FALLS_S := 0.42
const HAULED_S := 2.45
const WHOLE_S := 2.8
const DROP_M := 26.0
# The hook hangs so high over the ground, and the ball is so near to it when it goes up again.
const HANGS_M := 18.0
const NEAR_M := 33.0
const LEAST_M := 36.0
# It hangs no farther ahead than the ball rolls in this time.
const LEAD_S := 1.5
# So far beside the ball's way, so that it is never in the way of a jump: on the side its pilot looks to.
const BESIDE_M := 8.0
# When the ball turns it swings over to where the ball rolls now.
const FOLLOWS := Vector2(9.0, 3.5)
const SCALE := 3.2
const SWING_DEG := 30.0
const SHAKES_AT := 1.25
const IRON_R := 0.24
const PIECES := 12
const CAST_M := 34.0

var _hook := Node3D.new()
var _net: MeshInstance3D
var _cord: Array[MeshInstance3D] = []
var _grit := CPUParticles3D.new()
var _spot := Vector3.ZERO
var _way := Vector3.BACK
var _side := 1.0
var _hand := Vector3.ZERO
var _age := INF
var _ground


func _init() -> void:
	name = "EmptyHook"
	visible = false
	var iron := Ballast.scanned("nb3_w2_quarry_iron", 0.7)
	add_child(_hook)
	_hook.scale = Vector3.ONE * SCALE
	var bend: Array[Vector3] = [Vector3(0, 1.6, 0), Vector3(0, 0.5, 0)]
	for k in 13:
		var turn := lerpf(PI * 0.5, -PI * 0.95, k / 12.0)
		bend.append(Vector3(cos(turn) * 0.85, sin(turn) * 0.85 - 0.45, 0))
	Ballast.part(_hook, _tube(bend, IRON_R), iron)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.3
	ring.outer_radius = 0.62
	ring.rings = 20
	ring.ring_segments = 8
	var eye := Ballast.part(_hook, ring, iron)
	eye.position = Vector3.UP * 2.0
	eye.rotation.x = PI * 0.5
	# The net hangs limp over the bend.
	_net = Ballast.part(_hook, Ballast.bare_net(), Ballast.scanned("w1_mooring_rope", 0.0))
	_net.scale = Vector3(0.46, 0.6, 0.14)
	var line := CylinderMesh.new()
	line.top_radius = 0.14
	line.bottom_radius = 0.14
	line.height = 1.0
	line.radial_segments = 6
	var hemp := Ballast.scanned("w1_mooring_rope", 0.0)
	for i in PIECES:
		_cord.append(Ballast.part(self, line, hemp))
	_grit.mesh = Ballast.chip_mesh(1, 0.24)
	_grit.material_override = Ballast.granite()
	_grit.one_shot = true
	_grit.emitting = false
	_grit.amount = 14
	_grit.explosiveness = 0.35
	_grit.lifetime = 1.0
	_grit.local_coords = false
	_grit.direction = Vector3.DOWN
	_grit.spread = 25.0
	_grit.initial_velocity_max = 2.5
	_grit.gravity = Vector3.DOWN * 20.0
	_grit.scale_amount_min = 0.5
	_grit.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_grit.emission_sphere_radius = 0.8
	add_child(_grit)


# In front of the ball, wherever it rolls to while this lasts.
func show_to(ball: Vector3, v: Vector3, way: Vector3, terrain) -> void:
	_way = way
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	_side = -1.0 if lens != null and way.cross(-lens.global_basis.z).y > 0.0 else 1.0
	_ground = terrain
	_age = 0.0
	_spot = _before(ball, v)
	visible = true
	advance(0.0, _spot + Vector3.UP * 60.0, ball, v)
	_hook.reset_physics_interpolation()
	for piece in _cord:
		piece.reset_physics_interpolation()


func call_back() -> void:
	_age = INF
	visible = false


func up() -> bool:
	return _age < WHOLE_S


# The place in front of the ball that it reaches when the hook goes up again.
func _before(ball: Vector3, v: Vector3) -> Vector3:
	var at := ball + _way * maxf(LEAST_M, v.slide(Vector3.UP).length() * clampf(HAULED_S - _age, 0.0, LEAD_S) + NEAR_M) + _way.cross(Vector3.UP) * BESIDE_M * _side
	at.y = _ground.height(at.x, at.z) + HANGS_M
	return at


# Up from the hook, over, and to his hand, like a line that is cast.
static func _along_cord(hook: Vector3, hand: Vector3, t: float) -> Vector3:
	var over := hook.lerp(hand, 0.25) + Vector3.UP * CAST_M
	return hook.lerp(over, t).lerp(over.lerp(hand, t), t)


# Where he looks.
func place() -> Vector3:
	return _hook.global_position


# It stops, he shakes it, and it goes up: which of these began in this step, or "".
func advance(delta: float, hand: Vector3, ball: Vector3, v: Vector3) -> String:
	if _age >= WHOLE_S:
		return ""
	var before := _age
	_age += delta
	if v.slide(Vector3.UP).length() > 4.0:
		_way = v.slide(Vector3.UP).normalized()
	_spot = _spot.lerp(_before(ball, v), 1.0 - exp(-(FOLLOWS.x if _age < FALLS_S else FOLLOWS.y) * delta))
	if _age >= WHOLE_S:
		visible = false
		return ""
	var high := 0.0
	var swing := 0.0
	var turn := 0.25
	if _age < FALLS_S:
		var t := _age / FALLS_S
		high = DROP_M * (1.0 - t * t)
	else:
		var since := _age - FALLS_S
		high = -1.8 * exp(-4.5 * since) * sin(TAU * 1.9 * since)
		swing = deg_to_rad(SWING_DEG) * exp(-1.1 * since) * sin(TAU * 1.05 * since)
		turn += 0.45 * sin(TAU * 0.5 * since)
	var shaken := _age - SHAKES_AT
	if shaken > 0.0 and _age < HAULED_S:
		high += 0.9 * sin(TAU * 5.0 * shaken) * exp(-3.0 * shaken)
		swing += 0.16 * sin(TAU * 5.0 * shaken + 1.0) * exp(-3.0 * shaken)
	if _age > HAULED_S:
		high += DROP_M * 1.3 * pow((_age - HAULED_S) / (WHOLE_S - HAULED_S), 2.0)
	var side := _way.cross(Vector3.UP)
	_hook.global_basis = (Basis(_way, swing) * Basis(Vector3.UP, atan2(side.x, side.z) - PI * 0.5 + turn)).scaled(Vector3.ONE * SCALE)
	_hook.global_position = _spot + Vector3.UP * high + side * sin(swing) * 3.0
	# The net hangs from the bend and lags behind.
	_net.rotation.z = -swing * 1.6
	_net.position = Vector3(0, -1.2, 0) + Vector3.DOWN.rotated(Vector3.BACK, _net.rotation.z) * 1.4
	var from := _hook.global_transform * (Vector3.UP * 2.5)
	for i in PIECES:
		var to := _along_cord(_hook.global_transform * (Vector3.UP * 2.5), hand, float(i + 1) / PIECES)
		_cord[i].global_transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))) * Basis.from_scale(Vector3(1, from.distance_to(to), 1)), (from + to) * 0.5)
		from = to
	_grit.global_position = _hook.global_transform * (Vector3.DOWN * 3.0)
	for moment: Array in [["stops", FALLS_S], ["shaken", SHAKES_AT], ["hauled", HAULED_S]]:
		if before < moment[1] and _age >= moment[1]:
			if moment[0] == "shaken":
				_grit.restart()
				_grit.emitting = true
			return moment[0]
	return ""


# A round bar along these points, in the plane z = 0.
static func _tube(points: Array[Vector3], thick: float) -> ArrayMesh:
	const SIDES := 8
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in points.size():
		var way := (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
		var side := way.cross(Vector3.BACK)
		# Thin at the point of the hook.
		var girth := thick * (0.35 if k == points.size() - 1 else 1.0)
		for i in SIDES + 1:
			var turn := TAU * i / SIDES
			tool.set_uv(Vector2(float(i) / SIDES, k * 0.25))
			tool.add_vertex(points[k] + (side * cos(turn) + Vector3.BACK * sin(turn)) * girth)
	for k in points.size() - 1:
		for i in SIDES:
			var a := k * (SIDES + 1) + i
			for corner: int in [a, a + 1, a + SIDES + 2, a, a + SIDES + 2, a + SIDES + 1]:
				tool.add_index(corner)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()
