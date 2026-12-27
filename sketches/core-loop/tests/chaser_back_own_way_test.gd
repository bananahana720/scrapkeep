extends SceneTree

# Rule: a chaser's back is solid for the ball, and no hindrance on its own way. It drives along a wall that only its
# back touches as if the wall were not there, and after each step its back is solid again.
# PLANT --plant-held -> [the wall does not hold it]: its back takes part in its own way
# PLANT --plant-lost -> [its back is solid after each step]: a part stays off
const Chaser := preload("res://src/combat/chaser.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const T := preload("res://tests/support/t.gd")

const SPEED := 6.0
const GAP := 0.2


class Rider:
	extends Chaser

	func _physics_process(_delta: float) -> void:
		pass

	func ride() -> void:
		_slide_body()


var _t := T.new("chaser_back_own_way_test")
var _stand := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_stand)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		# The steps of a picture that has begun keep the old length.
		await process_frame
		await _pass(hz)
	_stand.free()
	quit(_t.verdict())


func _pass(hz: int) -> void:
	var at := Vector3(0.0, 20.0, 0.0)
	var body := Rider.new()
	body.setup(self, null, _stand, func(): return true, 1.0)
	_stand.add_child(body)
	body.global_position = at
	if T.plant_active("--plant-held"):
		Footprint.attach(body, "chaser", body.half_height)
	await physics_frame
	var owners := Array(body.get_shape_owners()).filter(func(id: int) -> bool: return not body.is_shape_owner_disabled(id))
	# A wall behind it, clear of its hull and in its back.
	var back := 0.0
	for id: int in owners:
		var solid: Shape3D = body.shape_owner_get_shape(id, 0)
		if solid is CylinderShape3D:
			back = maxf(back, body.shape_owner_get_transform(id).origin.z + solid.radius - body.radius)
	_t.check("%d Hz: its back reaches past its hull" % hz, back > GAP + 0.1, "%.2f m" % back)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40.0, 8.0, 1.0)
	wall.add_child(shape)
	_stand.add_child(wall)
	wall.global_position = at + Vector3(0.0, 0.0, body.radius + GAP + 0.5)
	# It stands near already: this is no way out of iron.
	body.ride()
	body.global_position = at
	for i in 2:
		await physics_frame
	var start := body.global_position
	for i in hz:
		body.velocity = Vector3(SPEED, 0.0, 0.0)
		body.ride()
		await physics_frame
	if T.plant_active("--plant-lost"):
		body.shape_owner_set_disabled(owners[-1], true)
	var way := body.global_position - start
	_t.check("%d Hz: the wall does not hold it" % hz, way.distance_to(Vector3(SPEED, 0.0, 0.0)) < 0.05, "it went %s" % way)
	_t.check("%d Hz: its back is solid after each step" % hz, owners.size() >= 6 and owners.all(func(id: int) -> bool: return not body.is_shape_owner_disabled(id)), "%d parts" % owners.size())
	wall.free()
	body.free()
