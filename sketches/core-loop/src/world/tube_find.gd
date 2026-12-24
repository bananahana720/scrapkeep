extends Node3D

# A deep iron tray bolted high on the wall of a water tube. What lies in it shows over the rim
# only from above, so a ball that rides the wall sees it and one on the floor sees a tray. It
# touches nothing: it folds up into the wall as the ball comes, before the two can meet. Nothing
# stops the lens either, so none of it is drawn while the lens passes close by. From below, a
# plate on the wall and two brackets show what holds it. The brackets are hinged and fold flat with it.
#   at      metres down the tube
#   share   where on the wall, as share of the way round from the bottom
#   rarities  what it pays

const CrackedCache := preload("res://src/world/cracked_cache.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")

const REACH := 4.0
const AHEAD_S := 0.12
const FOLD_S := 0.1
const TRAY := Vector3(1.5, 0.8, 3.0)
const IRON_M := 0.08
const PAY := "cracked_cache"
const CHEST_SCALE := 0.4
# The middle of the chest over the floor of the tray.
const CHEST_UP := 0.42
# How near the tray's hollow a lens counts as in it: nearer than this the tray fills the picture.
const LENS_NEAR := 1.6
# The plate it is bolted to: metres over and under the tray's floor, past its ends, and out from the wall's middle,
# far enough that the bend of the wall does not swallow its edges.
const PLATE_UP := 1.0
const PLATE_DOWN := 1.25
const PLATE_OUT := 0.26
const PLATE_PAST := 0.3
# A bracket's foot on the wall under the floor, its reach along the floor, how far in from the tray's end, how thick.
const KNEE_DOWN := 1.05
const KNEE_OUT := 1.4
const KNEE_IN := 0.35
const KNEE_M := 0.12

var rarities: Array
var _tray: MeshInstance3D
var _knees: Array[MeshInstance3D] = []
var _chest: Node3D
var _chest_at: Vector3
var _fold: Tween
var _taken := false


# `wall` is the place on the wall with x toward the middle of the tube, y up and z down the tube.
func build(row: Dictionary, wall: Transform3D, iron: Material) -> void:
	name = "Find"
	rarities = row["rarities"]
	transform = wall
	_tray = MeshInstance3D.new()
	_tray.name = "Tray"
	_tray.mesh = _tray_shape()
	_tray.material_override = iron
	add_child(_tray)
	var plate := MeshInstance3D.new()
	plate.name = "WallPlate"
	plate.mesh = _plate_shape()
	plate.material_override = iron
	add_child(plate)
	for end: float in [-1.0, 1.0]:
		var knee := MeshInstance3D.new()
		knee.name = "Knee"
		knee.mesh = _knee_shape()
		knee.material_override = iron
		knee.position = Vector3(0.0, -IRON_M, end * (TRAY.z * 0.5 - KNEE_IN))
		add_child(knee)
		_knees.append(knee)
	_chest = CrackedCache.painted_chest(self, EventKinds.activity_color(PAY))
	_chest.name = "Pay"
	_chest.transform = Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * CHEST_SCALE), Vector3(TRAY.x * 0.5, 0.0, 0.0))
	_chest_at = Vector3(TRAY.x * 0.5, CHEST_UP, 0.0)
	reset()
	# After the camera has moved.
	process_priority = 100


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and _chest != null:
		veil(camera.global_position)


# Draws the tray and what lies in it, unless that is gone or `lens` is in it or close to it.
func veil(lens: Vector3) -> void:
	var hollow := AABB(Vector3(0.0, -IRON_M, -TRAY.z * 0.5), Vector3(TRAY.x, TRAY.y + IRON_M, TRAY.z)).grow(LENS_NEAR)
	var clear := not hollow.has_point(global_transform.affine_inverse() * lens)
	_tray.visible = clear
	for knee in _knees:
		knee.visible = clear
	_chest.visible = clear and not _taken


func shows() -> bool:
	return _chest.visible


func reset() -> void:
	if _fold != null:
		_fold.kill()
	_tray.rotation = Vector3.ZERO
	for knee in _knees:
		knee.rotation = Vector3.ZERO
	_taken = false
	_chest.visible = true


func place() -> Vector3:
	return global_transform * _chest_at


# True once, in the step in which the ball reaches it.
func step(ball: Vector3, velocity: Vector3, _delta: float) -> bool:
	if _taken:
		return false
	var at := place()
	var near := Geometry3D.get_closest_point_to_segment(at, ball, ball + velocity * AHEAD_S)
	if near.distance_to(at) > REACH:
		return false
	_taken = true
	_chest.visible = false
	_fold = create_tween().set_parallel(true)
	_fold.tween_property(_tray, "rotation:z", PI * 0.5, FOLD_S)
	# Each turns toward the middle of the plate, where there is room for it.
	for knee in _knees:
		_fold.tween_property(knee, "rotation:y", signf(knee.position.z) * PI * 0.5, FOLD_S)
	return true


# The tray's floor and its three rims, the wall being the fourth.
static func boxes() -> Array[AABB]:
	var half := TRAY.z * 0.5
	return [AABB(Vector3(0.0, -IRON_M, -half), Vector3(TRAY.x, IRON_M, TRAY.z)),
		AABB(Vector3(TRAY.x - IRON_M, 0.0, -half), Vector3(IRON_M, TRAY.y, TRAY.z)),
		AABB(Vector3(0.0, 0.0, -half), Vector3(TRAY.x, TRAY.y, IRON_M)),
		AABB(Vector3(0.0, 0.0, half - IRON_M), Vector3(TRAY.x, TRAY.y, IRON_M))]


static func _tray_shape() -> ArrayMesh:
	var out := SurfaceTool.new()
	for part in boxes():
		var box := BoxMesh.new()
		box.size = part.size
		out.append_from(box, 0, Transform3D(Basis.IDENTITY, part.get_center()))
	return out.commit()


# The bolted plate on the wall.
static func _plate_shape() -> ArrayMesh:
	var out := SurfaceTool.new()
	var long := TRAY.z + PLATE_PAST * 2.0
	_box(out, Vector3(0.6, PLATE_UP + PLATE_DOWN, long), Vector3(PLATE_OUT - 0.3, (PLATE_UP - PLATE_DOWN) * 0.5, 0.0))
	for row: float in [PLATE_UP - 0.16, 0.16 - PLATE_DOWN]:
		for k in 7:
			_box(out, Vector3(0.1, 0.13, 0.13), Vector3(PLATE_OUT + 0.03, row, (k / 6.0 - 0.5) * (long - 0.32)))
	return out.commit()


# A bracket, hinged at the wall: a leg down the wall, an arm under the floor and a brace between their ends.
static func _knee_shape() -> ArrayMesh:
	var out := SurfaceTool.new()
	var brace := Vector3(KNEE_OUT, KNEE_DOWN, 0.0)
	_box(out, Vector3(KNEE_OUT, KNEE_M, KNEE_M), Vector3(KNEE_OUT * 0.5, -KNEE_M * 0.5, 0.0))
	_box(out, Vector3(KNEE_M, KNEE_DOWN, KNEE_M), Vector3(KNEE_M * 0.5, -KNEE_DOWN * 0.5, 0.0))
	_box(out, Vector3(brace.length(), KNEE_M, KNEE_M), Vector3(KNEE_OUT * 0.5, -KNEE_DOWN * 0.5, 0.0), brace.angle_to(Vector3.RIGHT))
	return out.commit()


static func _box(out: SurfaceTool, size: Vector3, middle: Vector3, lean := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	out.append_from(box, 0, Transform3D(Basis(Vector3.BACK, lean), middle))
