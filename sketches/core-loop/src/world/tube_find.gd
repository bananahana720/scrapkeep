extends Node3D

# A deep iron tray bolted high on the wall of a water tube. What lies in it shows over the rim
# only from above, so a ball that rides the wall sees it and one on the floor sees a tray. It
# touches nothing: it folds up into the wall as the ball comes, before the two can meet.
#   at      metres down the tube
#   share   where on the wall, as share of the way round from the bottom
#   rarities  what it pays

const ActivityView := preload("res://src/world/activity_view.gd")

const REACH := 4.0
const AHEAD_S := 0.12
const FOLD_S := 0.1
const TRAY := Vector3(1.5, 0.8, 3.0)
const IRON_M := 0.08
const GEM := "cracked_cache"
const GEM_SCALE := 0.62
const GEM_UP := 0.42
const SPIN := 2.4

var rarities: Array
var _tray: MeshInstance3D
var _gem: Node3D
var _gem_at: Vector3
var _fold: Tween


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
	_gem = ActivityView.gem(GEM, false)
	_gem.scale = Vector3.ONE * GEM_SCALE
	_gem_at = Vector3(TRAY.x * 0.5, GEM_UP, 0.0)
	add_child(_gem)
	reset()


func reset() -> void:
	if _fold != null:
		_fold.kill()
	_tray.rotation = Vector3.ZERO
	_gem.visible = true
	_place_gem()


func place() -> Vector3:
	return global_transform * _gem_at


# True once, in the step in which the ball reaches it.
func step(ball: Vector3, velocity: Vector3, delta: float) -> bool:
	if not _gem.visible:
		return false
	_gem.rotate_y(SPIN * delta)
	_place_gem()
	var at := place()
	var near := Geometry3D.get_closest_point_to_segment(at, ball, ball + velocity * AHEAD_S)
	if near.distance_to(at) > REACH:
		return false
	_gem.visible = false
	_fold = create_tween()
	_fold.tween_property(_tray, "rotation:z", PI * 0.5, FOLD_S)
	return true


func _place_gem() -> void:
	var middle := ActivityView.GEM_UP_M * GEM_SCALE
	_gem.position = _gem_at + Vector3.DOWN * middle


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
