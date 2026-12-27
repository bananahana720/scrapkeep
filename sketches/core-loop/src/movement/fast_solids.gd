extends Node

# A machine is solid and moves itself with unlimited force, so the ball it touches is thrown at the machine's own speed.
# Machines are set on by many hands: a leap, a fall, a step at a distance, a lift, a way out of the ground. So the rule
# stands here once, after all of them and before the engine's step: one whose next touch would throw the ball harder than
# an ordinary ram lets it pass, and is solid again when it is slower and clear of the ball. The ball is never touched.
# A blow keeps its written shove, and a ram is not lost by it: it lands once, when the two hulls meet.
# Wardens and bosses are so large that a ball inside them is seen. They stay solid up to SolidWatch.MOST_MPS, and the ball
# takes no more than a shove from their touch (rigid_ball.gd). Their fights say themselves when it may pass.

const SolidWatch := preload("res://src/movement/solid_watch.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")

const GROUP := &"enemy"
# Beyond this no machine's body reaches the ball. The largest are 20 m wide.
const NEAR_M := 40.0
const AFTER_ALL := 100000
const THROWS_MPS := SolidWatch.THROWS_MPS
const SKIN_M := 0.05

var _ball: RigidBody3D
var _exceptions: ExceptionHold
# instance id -> where it stood after the last step
var _was := {}
# The ids of those that pass and have not met the ball yet.
var _unmet := {}
var _met: Callable


# `met` is told of a body that passes, in the tick its hull meets the ball, with the ball's way out of it.
func _init(ball: RigidBody3D, exceptions: ExceptionHold, met: Callable) -> void:
	_ball = ball
	_exceptions = exceptions
	_met = met
	process_physics_priority = AFTER_ALL


func _physics_process(delta: float) -> void:
	var ball := _ball.global_position
	var now := {}
	var most := SolidWatch.MOST_MPS * delta
	var throws := THROWS_MPS * delta
	var reach := _ball.linear_velocity.length() * delta + SKIN_M
	for node in get_tree().get_nodes_in_group(GROUP):
		var body := node as PhysicsBody3D
		if body == null:
			continue
		var at := body.global_transform
		var id := body.get_instance_id()
		now[id] = at
		# One that becomes solid in this very tick strikes with this tick's step too.
		if not _was.has(id):
			continue
		if body.collision_layer == 0 or at.origin.distance_squared_to(ball) > NEAR_M * NEAR_M:
			_exceptions.take_back(body)
			if not _exceptions.lent(body):
				_unmet.erase(id)
			continue
		var stride := stride_at(ball, _was[id], at)
		# Slow enough, solid and owed nothing: nearly every machine in every step.
		if stride <= throws and not _unmet.has(id) and not _exceptions.lent(body):
			continue
		var big: bool = body.has_method("is_big_body") and body.is_big_body()
		if stride > most or (stride > throws and not big and (_exceptions.lent(body) or _comes_at(body, ball, _was[id], at, reach))):
			if not _exceptions.holding(body):
				_exceptions.lend(body)
				_unmet[id] = true
		elif big and _exceptions.lent(body):
			_exceptions.take_back_large(body)
		elif _exceptions.lent(body):
			_exceptions.take_back(body)
			# It came to stand in the ball, and what was owed there has been told.
			if not _unmet.has(id) and _exceptions.lent(body) and body.has_method("steps_off_ball"):
				body.steps_off_ball()
		if _unmet.has(id):
			if not _exceptions.lent(body):
				_unmet.erase(id)
			else:
				var out := _exceptions.way_out_of(body)
				if out != Vector3.ZERO:
					_unmet.erase(id)
					_met.call_deferred(body, out)
	_was = now


# Whether its hull is at the ball now, and came on.
func _comes_at(body: PhysicsBody3D, ball: Vector3, from: Transform3D, to: Transform3D, reach: float) -> bool:
	var out := _exceptions.way_out_of(body, reach)
	return out != Vector3.ZERO and (ball - from * (to.affine_inverse() * ball)).dot(out) > 0.0


# How far the body's own matter that is now at `point` has come, by its travel and its turn together.
static func stride_at(point: Vector3, from: Transform3D, to: Transform3D) -> float:
	return (from * (to.affine_inverse() * point)).distance_to(point)
