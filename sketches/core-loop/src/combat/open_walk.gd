extends RefCounted

# Between two thoughts a machine in the crowd walks straight on. Where nothing solid but the ground stands near, the sweep
# against the park finds only that ground, and it is the dearest part of the step. This says where the sweep can be left out,
# and how high above the map's ground the last sweep left the feet.

const Tuning := preload("res://src/movement/tuning.gd")

# Room around the body that must be empty, and for how long one look holds. Together: a machine at 8 m/s and something that
# moves towards it at 7 m/s do not meet in between.
const ROOM_M := 1.5
const LOOK_S := 0.08
# The height of the feet above the map's ground that the last sweep left is kept, so nothing jumps. Higher up than this the
# machine stands on something the map does not know, or on the edge of a broad foot that tips as it walks and turns.
const FEET_M := 0.06
# Ground that rises or falls more than this in one step is left to the sweep.
const STEP_M := 0.05
const BALL_M := 1.5
# Heightmap tiles plus nearby walls/props; high enough that overlapping tile corners cannot crowd out a wall shape.
const ANSWERS := 16

var lift := 0.0
# The last step was walked without a sweep, so what the engine says about walls is older than that.
var unswept := false
var _looked := -1
var _clear := false
var _room: SphereShape3D
var _look: PhysicsShapeQueryParameters3D


# Whether nothing solid but the ground stands near `body`. Asks the engine once in LOOK_S of the game.
func is_open(body: CharacterBody3D, reach: float, delta: float) -> bool:
	var now := Engine.get_physics_frames()
	if _looked < 0 or (now - _looked) * delta >= LOOK_S:
		_looked = now
		_clear = _only_ground(body, reach + ROOM_M)
	return _clear


func forget() -> void:
	_looked = -1
	_clear = false
	lift = 0.0
	unswept = false


# Whether the ball can touch a body of this reach within the step.
static func ball_may_come(from: Vector3, reach: float, pace: float, player: Variant, delta: float) -> bool:
	var room: float = reach + Tuning.RADIUS + BALL_M + (pace + player.state.velocity.length()) * delta
	return from.distance_squared_to(player.ball_position()) < room * room


func _only_ground(body: CharacterBody3D, room: float) -> bool:
	if _look == null:
		_room = SphereShape3D.new()
		_look = PhysicsShapeQueryParameters3D.new()
		_look.shape = _room
		_look.collision_mask = 1
	if _room.radius != room:
		_room.radius = room
	_look.transform = Transform3D(Basis.IDENTITY, body.global_position)
	for hit in body.get_world_3d().direct_space_state.intersect_shape(_look, ANSWERS):
		var shape := PhysicsServer3D.body_get_shape(hit["rid"], hit["shape"])
		if PhysicsServer3D.shape_get_type(shape) != PhysicsServer3D.SHAPE_HEIGHTMAP:
			return false
	return true
