extends Node3D

# A deep iron tray bolted high on the wall of a water tube. What lies in it shows over the rim
# only from above, so a ball that rides the wall sees it and one on the floor sees a tray. It
# touches nothing: it folds up into the wall as the ball comes, before the two can meet. Nothing
# stops the lens either, so what lies in it is not drawn while the lens passes through the tray.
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
# How near the tray's hollow a lens counts as in it: what it covers in one frame at speed.
const LENS_NEAR := 0.6

var rarities: Array
var _tray: MeshInstance3D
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


# Draws what lies in the tray, unless it is gone or `lens` looks from inside.
func veil(lens: Vector3) -> void:
	var hollow := AABB(Vector3(0.0, -IRON_M, -TRAY.z * 0.5), Vector3(TRAY.x, TRAY.y + IRON_M, TRAY.z)).grow(LENS_NEAR)
	_chest.visible = not _taken and not hollow.has_point(global_transform.affine_inverse() * lens)


func shows() -> bool:
	return _chest.visible


func reset() -> void:
	if _fold != null:
		_fold.kill()
	_tray.rotation = Vector3.ZERO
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
	_fold = create_tween()
	_fold.tween_property(_tray, "rotation:z", PI * 0.5, FOLD_S)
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
