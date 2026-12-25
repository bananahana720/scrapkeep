extends Node3D

# The clock's one long hand. It swings round after the ball, comes down where the floor was marked, and lies there as
# a ramp up into the Mind. Its last metres are a bridge a ball rolls under, so the hand never walls the Mind off.
# It reads the ball and never writes to it.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const GivesWay := preload("res://src/boss/mind_gives_way.gd")

enum Pose { UP, FALLING, DOWN, LIMP }

const ROOT_R := 4.4
const BRIDGE_R := 9.5
const TIP_R := 27.0
const ROOT_UP := 3.2
const BRIDGE_THICK := 0.5
const TIP_UP := 0.06
const TOP_HALF := 1.15
const FLANK := 0.5
const RISE := 1.25
const STEPS := 14
const LIFT := deg_to_rad(38.0)
const COCKED := deg_to_rad(52.0)
const SINK := 3.4
const SINK_SECONDS := 1.4
const TURN_RATE := 3.4
const RAISE_RATE := 7.0
const CLEAR := 1.3
# It comes up again when the ball is this far off it.
const CLEAR_AGAIN := 2.0
const UNDER := ROOT_UP - BRIDGE_THICK - CLEAR
const STRIPES := 5
const DROP_FROM := 0.86

var pose := Pose.UP
var heading := Vector3.FORWARD

var _arm: Node3D
var _body: StaticBody3D
var _shape: CollisionShape3D
var _pitch := LIFT
var _cocked := 0.0
var _sunk := 0.0
var _give := GivesWay.new()
var _edge: StandardMaterial3D


# Height of the ramp above the floor, `r` metres out from the axle.
static func height_at(r: float) -> float:
	if r < ROOT_R or r > TIP_R:
		return 0.0
	return TIP_UP + (ROOT_UP - TIP_UP) * pow((TIP_R - maxf(r, BRIDGE_R)) / (TIP_R - BRIDGE_R), RISE)


static func half_at(r: float) -> float:
	return TOP_HALF + (height_at(r) * FLANK if r >= BRIDGE_R else 0.0)


func _init() -> void:
	name = "ClockHand"
	_arm = Node3D.new()
	add_child(_arm)
	var blade := MeshInstance3D.new()
	blade.name = "Blade"
	blade.mesh = PropMeshes.cached_mesh("mind_clock_hand", _blade)
	blade.material_override = _thins(PropMeshes.weathered_material(Palette.BRASS, 0.6, 0.35))
	_arm.add_child(blade)
	_edge = _thins(Palette.solid(Palette.SAND, 0.6, false))
	var marks := MeshInstance3D.new()
	marks.name = "Chevrons"
	marks.mesh = PropMeshes.cached_mesh("mind_clock_hand_marks", _chevrons)
	marks.material_override = _edge
	_arm.add_child(marks)
	_body = StaticBody3D.new()
	_body.name = "HandRamp"
	_body.collision_mask = 0
	_body.collision_layer = 0
	_shape = CollisionShape3D.new()
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(_skin(true))
	_shape.shape = solid
	_body.add_child(_shape)
	add_child(_body)
	_apply()


# It sweeps between the ball and the camera, so what is close to the camera thins out.
static func _thins(look: StandardMaterial3D) -> StandardMaterial3D:
	var mat := look.duplicate() as StandardMaterial3D
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 9.0
	return mat


# Swing round after a point. The hand is slower than a fast ball.
func track(toward: Vector3, delta: float) -> void:
	var flat := Vector3(toward.x - global_position.x, 0.0, toward.z - global_position.z)
	if pose != Pose.UP or flat.length() < 0.5:
		return
	var turn := heading.signed_angle_to(flat.normalized(), Vector3.UP)
	heading = heading.rotated(Vector3.UP, clampf(turn, -TURN_RATE * delta, TURN_RATE * delta))


# Where it will come down is settled. `share` is how far through the warning it is.
func cock(toward: Vector3, share: float) -> void:
	heading = toward
	_cocked = share


func slam() -> void:
	pose = Pose.FALLING
	_give.down = 0.0
	_cocked = 0.0


func lift() -> void:
	pose = Pose.UP
	_solid(false)


# The clock is over: its hand drops flat and sinks into the floor.
func go_limp() -> void:
	pose = Pose.LIMP
	_solid(false)


func lying() -> bool:
	return pose == Pose.DOWN


func solid() -> bool:
	return _body.collision_layer != 0


# World height of the hand over a point, or -INF where it is not lying.
func surface(point: Vector3) -> float:
	if pose != Pose.DOWN or not _give.stands():
		return -INF
	var up := ramp_height(_from_axle(point - global_position))
	return global_position.y + up if up > 0.0 else -INF


# Height of the hand above the floor at a point seen from the hand itself, and nothing beside it or below its bridge.
static func ramp_height(at: Vector3) -> float:
	var off := absf(at.z)
	if at.x < ROOT_R or at.x > TIP_R or off > half_at(at.x) or (at.x < BRIDGE_R and at.y < UNDER):
		return 0.0
	if at.x < BRIDGE_R:
		return ROOT_UP
	return minf(height_at(at.x), (half_at(at.x) - off) / FLANK)


func _from_axle(way: Vector3) -> Vector3:
	return Vector3(way.dot(heading), way.y, way.dot(heading.cross(Vector3.UP)))


func over(ball: Vector3, margin: float) -> bool:
	var local := ball - global_position
	var r := Vector3(local.x, 0.0, local.z).dot(heading)
	var off := absf(local.dot(heading.cross(Vector3.UP)))
	if r < BRIDGE_R - margin and local.y < UNDER:
		return false
	return r > ROOT_R - margin and r < TIP_R + margin and off < half_at(clampf(r, ROOT_R, TIP_R)) + margin


func step(delta: float, ball: Vector3, velocity := Vector3.ZERO) -> void:
	match pose:
		Pose.FALLING:
			_pitch = 0.0
			pose = Pose.DOWN
		Pose.DOWN:
			_pitch = 0.0
			_give.step(delta, _from_axle(ball - global_position), _from_axle(velocity), ramp_height, not over(ball, CLEAR_AGAIN))
			if not _give.stands():
				_solid(false)
			elif not solid() and not over(ball, CLEAR):
				_solid(true)
		Pose.LIMP:
			_sunk = move_toward(_sunk, SINK, SINK * delta / SINK_SECONDS)
			_pitch = lerpf(_pitch, 0.0, 1.0 - exp(-6.0 * delta))
			visible = _sunk < SINK
		_ when _cocked > DROP_FROM:
			var fallen := (_cocked - DROP_FROM) / (1.0 - DROP_FROM)
			_pitch = COCKED * (1.0 - fallen * fallen)
		_:
			_pitch = lerpf(_pitch, lerpf(LIFT, COCKED, _cocked), 1.0 - exp(-RAISE_RATE * delta))
	if pose == Pose.UP:
		_give.down = move_toward(_give.down, 0.0, delta / GivesWay.RISE_S)
	if pose != Pose.LIMP:
		_sunk = SINK * _give.down
	_edge.emission_energy_multiplier = FlashGuard.emit(0.6 + 1.6 * _cocked)
	_apply()


func _solid(on: bool) -> void:
	_body.collision_layer = 1 if on else 0


func _apply() -> void:
	var out := heading if heading.length() > 0.5 else Vector3.FORWARD
	basis = Basis(out, Vector3.UP, out.cross(Vector3.UP))
	_arm.position = Vector3(ROOT_R * (1.0 - cos(_pitch)), 0.9 * minf(1.0, _pitch / LIFT) - _sunk, 0.0)
	_arm.rotation = Vector3(0.0, 0.0, _pitch)


static func _skin(solid: bool) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var rows := []
	for i in STEPS + 1:
		var r := lerpf(BRIDGE_R, TIP_R, float(i) / STEPS)
		var up := height_at(r)
		var half := half_at(r)
		rows.append([Vector3(r, -0.02, -half), Vector3(r, up, -TOP_HALF), Vector3(r, up, TOP_HALF), Vector3(r, -0.02, half)])
	for i in STEPS:
		for k in 3:
			_quad(faces, rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1])
		if not solid:
			_quad(faces, rows[i][3], rows[i + 1][3], rows[i + 1][0], rows[i][0])
	_quad(faces, rows[0][0], rows[0][1], rows[0][2], rows[0][3])
	var ends := []
	for r in [ROOT_R, BRIDGE_R]:
		var low := ROOT_UP - BRIDGE_THICK
		ends.append([Vector3(r, low, -TOP_HALF), Vector3(r, ROOT_UP, -TOP_HALF), Vector3(r, ROOT_UP, TOP_HALF), Vector3(r, low, TOP_HALF)])
	for k in 4:
		_quad(faces, ends[0][k], ends[1][k], ends[1][(k + 1) % 4], ends[0][(k + 1) % 4])
	_quad(faces, ends[0][0], ends[0][1], ends[0][2], ends[0][3])
	return faces


static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	out.append_array([a, c, b, a, d, c])


static func _mesh_of(faces: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in faces:
		st.set_uv(Vector2(p.x, p.z) * 0.25)
		st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


static func _blade() -> ArrayMesh:
	return _mesh_of(_skin(false))


# Arrow bands that point up the hand: this is a way in.
static func _chevrons() -> ArrayMesh:
	var faces := PackedVector3Array()
	for i in STRIPES:
		var r := lerpf(TIP_R - 3.5, BRIDGE_R + 2.5, float(i) / (STRIPES - 1))
		for side in [-1.0, 1.0]:
			var a := Vector3(r, height_at(r) + 0.05, side * TOP_HALF * 0.95)
			var b := Vector3(r - 1.6, height_at(r - 1.6) + 0.05, 0.0)
			var c := Vector3(r - 2.4, height_at(r - 2.4) + 0.05, 0.0)
			var d := Vector3(r - 0.8, height_at(r - 0.8) + 0.05, side * TOP_HALF * 0.95)
			if side > 0.0:
				_quad(faces, a, b, c, d)
			else:
				_quad(faces, d, c, b, a)
	return _mesh_of(faces)
