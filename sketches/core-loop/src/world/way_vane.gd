extends MeshInstance3D

# An arrow that stands upright over a cable's hoop and points the way the cable runs. Whoever comes from the side sees all of
# it, whoever comes along the cable sees little more than its edge. It calls while a ball comes from a wrong side.
const CableHoop := preload("res://src/world/cable_hoop.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")

# In the hoop's radius: how long it is, and how high its middle is over the hoop's.
const LONG := 1.5
const UP := 1.72
# In its own length: its outline from the tip to the tail, upper half, the pale face within the dark plate, how far the
# face stands off the plate, and the mast that carries it, down to the crown of the hoop.
const PLATE: PackedVector2Array = [Vector2(0.5, 0.0), Vector2(0.1, 0.27), Vector2(0.1, 0.12), Vector2(-0.3, 0.12), Vector2(-0.42, 0.24), Vector2(-0.56, 0.24), Vector2(-0.44, 0.0)]
const FACE: PackedVector2Array = [Vector2(0.43, 0.0), Vector2(0.14, 0.195), Vector2(0.14, 0.08), Vector2(-0.32, 0.08), Vector2(-0.44, 0.2), Vector2(-0.49, 0.2), Vector2(-0.39, 0.0)]
const FACE_OFF := 0.02
const MAST: PackedVector2Array = [Vector2(-0.03, -0.1), Vector2(0.03, -0.1), Vector2(0.03, -0.46), Vector2(-0.03, -0.46)]
# A cable that runs less than this far along the ground has no arrow.
const LEVEL_M := 1.0
# While it calls it lights up and jabs the way it points: how fast it begins, how long it goes on after the ball turns away,
# how bright it is, how far a jab goes in its own length, and how long one takes. At rest its cream is worn that much darker.
const CALLS_S := 0.2
const STAYS_S := 2.5
const LIT := 0.9
const JAB := 0.22
const JAB_S := 0.6
const WORN := 0.45
const FACE_PART := 1

var _from: Vector3
var _to: Vector3
var _bright: Color
var _stands: Vector3
var _jab: Vector3
# The face's paint, and the thin one it wears while the hoop thins before the lens.
var _faces: Array[BaseMaterial3D] = []
var _left_s := 0.0
var _calls := 0.0
var _jab_at := 0.0


static func fits(from: Vector3, to: Vector3) -> bool:
	return Vector2(to.x - from.x, to.z - from.z).length() > LEVEL_M


func _init(from: Vector3, to: Vector3, radius: float, for_world: int) -> void:
	name = "WayVane"
	_from = from
	_to = to
	var plate := _paint(for_world, "lamp_steel")
	var face := _paint(for_world, "chalk")
	_bright = face.albedo_color
	face.albedo_color = _bright.darkened(WORN)
	face.emission_enabled = true
	face.emission = _bright
	face.emission_energy_multiplier = 0.0
	var long := LONG * radius
	var drawn := ArrayMesh.new()
	_add_sheets(drawn, [_arrow(PLATE), MAST], long, [0.0], plate)
	_add_sheets(drawn, [_arrow(FACE)], long, [-FACE_OFF, FACE_OFF], face)
	mesh = drawn
	# Its length lies along the model's x axis.
	transform = Transform3D(Basis.looking_at(Vector3(to.x - from.x, 0.0, to.z - from.z)) * Basis(Vector3.UP, PI * 0.5), from + Vector3.UP * UP * radius)
	visibility_range_end = GuideMarks.VIEW_END_M
	_stands = position
	_jab = basis.x * JAB * long
	_faces.append(face)


# It thins and darkens together with its hoop.
func stand_on(hoop: Node3D) -> void:
	_faces.append(HoopFade.fix_to_hoop(hoop, self, FACE_PART) as BaseMaterial3D)


# `takes`: the cable may take this ball, and has not.
func step(delta: float, ball: Vector3, velocity: Vector3, takes: bool) -> void:
	if not takes:
		_left_s = 0.0
	elif CableHoop.comes_wrong(ball, velocity, _from, _to):
		_left_s = STAYS_S
	else:
		_left_s = maxf(0.0, _left_s - delta)
	if _left_s <= 0.0 and _calls <= 0.0:
		return
	_calls = move_toward(_calls, float(_left_s > 0.0), delta / CALLS_S)
	_jab_at = fposmod(_jab_at + delta / JAB_S, 1.0) if _calls > 0.0 else 0.0
	# Out fast, back slowly.
	var out := 0.0 if MotionPrefs.reduced_motion else _calls * (1.0 - _jab_at) * smoothstep(0.0, 0.25, _jab_at)
	position = _stands + _jab * out
	for face in _faces:
		face.albedo_color = Color(_bright.darkened(WORN * (1.0 - _calls)), face.albedo_color.a)
		var _applied := FlashGuard.set_emission(face, 0.0, _calls * LIT)


# The scanned surface of the world's iron under one colour of paint.
static func _paint(for_world: int, colour: String) -> StandardMaterial3D:
	var paint := GuideMarks.make_world_pbr_material(for_world, GuideMarks.WORLD_LOOKS[for_world][colour], 0.0, 0.8)
	paint.albedo_texture = null
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


# The whole outline from its upper half.
static func _arrow(half: PackedVector2Array) -> PackedVector2Array:
	var whole := half.duplicate()
	for i in range(half.size() - 2, 0, -1):
		var _more := whole.append(Vector2(half[i].x, -half[i].y))
	return whole


# Flat sheets stood on edge, each drawn so far to the side of the middle.
static func _add_sheets(drawn: ArrayMesh, outlines: Array[PackedVector2Array], long: float, asides: Array[float], paint: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for outline in outlines:
		for aside in asides:
			for k in Geometry2D.triangulate_polygon(outline):
				st.add_vertex(Vector3(outline[k].x, outline[k].y, aside) * long)
	st.generate_normals()
	st.set_material(paint)
	var _done := st.commit(drawn)
