extends Node3D

# The belt of the ball shows which way its build leans: teeth for ramming, ports for shooting, one after the other for both.
# It is one change of outline that a player learns once, however many parts are stuck to the ball.

const Parts := preload("res://src/build/parts.gd")
const Palette := preload("res://src/core/palette.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
# So many parts of one kind turn the belt. With this many of each it shows both.
const LEANS_AT := 3
const BOTH_AT := 2
const FULL_AT := 6
const PLACES := 12
const TOOTH := 0.34
const PORT := 0.24
# How much longer they are at a full build.
const GROWS := 0.5

var _teeth := _row(_cone(0.0, 0.15, TOOTH, 4), Palette.ARC)
var _ports := _row(_cone(0.115, 0.14, PORT, 8), Palette.VERDIGRIS)
var _bores := _row(_cone(0.07, 0.07, PORT + 0.02, 8), Palette.CHARCOAL)


func _init() -> void:
	name = "BuildBelt"
	for row: MultiMeshInstance3D in [_teeth, _ports, _bores]:
		add_child(row)


# How many teeth and how many ports a ball with these parts has.
static func places_for(held: Array) -> Vector2i:
	var kinds: Vector2i = Parts.ram_and_gun(held)
	if kinds.x >= BOTH_AT and kinds.y >= BOTH_AT:
		return Vector2i(PLACES / 2, PLACES / 2)
	if kinds.x >= LEANS_AT:
		return Vector2i(PLACES, 0)
	return Vector2i(0, PLACES) if kinds.y >= LEANS_AT else Vector2i.ZERO


func show_parts(held: Array, ring: Vector2) -> void:
	var places := places_for(held)
	var kinds: Vector2i = Parts.ram_and_gun(held)
	visible = places != Vector2i.ZERO and ring != Vector2.ZERO
	if not visible:
		return
	var turns := turns_of(places)
	_stand(_teeth, turns[0], ring, _stretch(kinds.x), TOOTH)
	_stand(_ports, turns[1], ring, _stretch(kinds.y), PORT)
	_stand(_bores, turns[1], ring, _stretch(kinds.y), PORT)


static func _stretch(count: int) -> float:
	return 1.0 + GROWS * clampf(float(count - BOTH_AT) / float(FULL_AT - BOTH_AT), 0.0, 1.0)


# Where on the belt each one stands. Half a place is left free straight behind the ball, where the camera looks in.
static func turns_of(places: Vector2i) -> Array[PackedFloat32Array]:
	var both := places.x > 0 and places.y > 0
	var out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for kind in 2:
		for i in places[kind]:
			var place := i * 2 + kind if both else i
			var _added := out[kind].append(TAU * (float(place) + 0.5) / float(PLACES))
	return out


static func _stand(row: MultiMeshInstance3D, turns: PackedFloat32Array, ring: Vector2, stretch: float, length: float) -> void:
	row.multimesh.visible_instance_count = turns.size()
	for i in turns.size():
		var out := Vector3(sin(turns[i]), 0.0, cos(turns[i]))
		var stand := Basis(out.cross(Vector3.UP), out * stretch, Vector3.UP)
		row.multimesh.set_instance_transform(i, Transform3D(stand, out * (ring.x + length * stretch * 0.4) + Vector3.UP * ring.y))


static func _cone(tip: float, foot: float, length: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = tip
	mesh.bottom_radius = foot
	mesh.height = length
	mesh.radial_segments = sides
	mesh.rings = 0
	return mesh


static func _row(mesh: Mesh, color: Color) -> MultiMeshInstance3D:
	var row := MultiMeshInstance3D.new()
	row.multimesh = MultiMesh.new()
	row.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	row.multimesh.mesh = mesh
	row.multimesh.instance_count = PLACES
	row.multimesh.visible_instance_count = 0
	row.material_override = Palette.solid(color)
	row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The rolling shell cuts away what faces the camera, so that the pilot shows. The belt stands beside the window.
	row.set_meta(BallLooks.RIDER_META, true)
	row.set_meta("no_ink", true)
	return row
