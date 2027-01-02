extends MeshInstance3D

# An arrow that stands upright over a cable's hoop and points the way the cable runs. Whoever comes from the side sees all of
# it, whoever comes along the cable sees little more than its edge. It lights up while a ball comes from a wrong side.
const CableHoop := preload("res://src/world/cable_hoop.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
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
# How fast it lights up, how long it stays lit after the ball turns away, and how bright it is.
const LIGHTS_S := 0.2
const STAYS_S := 2.5
const LIT := 0.9
const FACE_PART := 1
const LAMP := Color("ff8a1f")

var _from: Vector3
var _to: Vector3
var _rest: Color
var _left_s := 0.0
var _lit := 0.0


static func fits(from: Vector3, to: Vector3) -> bool:
	return Vector2(to.x - from.x, to.z - from.z).length() > LEVEL_M


func _init(from: Vector3, to: Vector3, radius: float, for_world: int) -> void:
	name = "WayVane"
	_from = from
	_to = to
	var plate := _paint(for_world, "lamp_steel")
	var face := _paint(for_world, "chalk")
	_rest = face.albedo_color
	face.emission_enabled = true
	face.emission = LAMP
	face.emission_energy_multiplier = 0.0
	var long := LONG * radius
	var drawn := ArrayMesh.new()
	_add_sheets(drawn, [_arrow(PLATE), MAST], long, [0.0], plate)
	_add_sheets(drawn, [_arrow(FACE)], long, [-FACE_OFF, FACE_OFF], face)
	mesh = drawn
	# Its length lies along the model's x axis.
	transform = Transform3D(Basis.looking_at(Vector3(to.x - from.x, 0.0, to.z - from.z)) * Basis(Vector3.UP, PI * 0.5), from + Vector3.UP * UP * radius)
	visibility_range_end = GuideMarks.VIEW_END_M


func step(delta: float, ball: Vector3, velocity: Vector3, rides: bool) -> void:
	_left_s = STAYS_S if rides and CableHoop.comes_wrong(ball, velocity, _from, _to) else maxf(0.0, _left_s - delta)
	_lit = move_toward(_lit, float(_left_s > 0.0), delta / LIGHTS_S)
	# The paint that is on it now: a copy of it while it thins before the lens. In the sun a glow alone would not show.
	var paint: BaseMaterial3D = get_active_material(FACE_PART)
	paint.albedo_color = Color(_rest.lerp(paint.emission, _lit), paint.albedo_color.a)
	var _applied := FlashGuard.set_emission(paint, 0.0, _lit * LIT)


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
