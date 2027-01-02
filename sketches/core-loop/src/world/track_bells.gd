extends Node3D
# Bells in a row, each in a gate of timber that a ball rolls through. Its clapper hangs down to where the ball comes, so whoever
# rolls into it rings it. Nothing of a bell is solid, only the legs of its gate: it rings and the ball rolls on as it was.
# Each says in "sets" what it moves, and is "lit" for as long as that is what counts, see light().
#
# `rows` are great_rows.gd "bells".

const BallStep := preload("res://src/movement/ball_step.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# `hard` 0 to 1 is how hard, `way` where the ball was going.
signal rung(which: int, hard: float, way: Vector3)
signal lamps_changed

# The clapper's foot over the ground, and how wide it is over the mouth of its bell.
const FOOT_UP_M := 1.25
const FOOT_WIDE := 0.24
# The lip of the bell is well over a ball, and more so for a big one.
const LIP_UP_M := 2.7
const LIP_UP := 0.25
# From the lip to where it hangs, for a mouth of one metre.
const TALL := 1.62
# Its gate, as shares of how high the bell hangs: the head beam, the legs beside the middle, how thick they are.
const HUNG_AT := 0.92
const LEG_AT := 1.03
const LEG_THICK := 0.10
# But never nearer than this: a road is 9 m wide to each side, and a ball that keeps to it meets no leg.
const LEG_LEAST_M := 12.0
# So long after a ring the clapper swings too wildly to be rung again.
const REST_S := 0.45
const HARD_AT := 40.0

# Each: "at" on the ground, "mouth_m", "hung_m" how high it hangs, "size" of its gate, "leg_m" from the middle to a leg, "turn", "note", "sets", "lit", "rest".
var bells: Array[Dictionary] = []
var _ball: PlayerBall
var _was := Vector3.INF


# `ground` tells the height at x, z.
func hang(ball_ref: PlayerBall, rows: Array, ground: Callable) -> void:
	_ball = ball_ref
	for row: Dictionary in rows:
		var at := Vector3(row.at[0], 0.0, row.at[1])
		at.y = ground.call(at.x, at.z)
		var hung: float = LIP_UP_M + (LIP_UP + TALL) * float(row.mouth_m)
		var one := {"at": at, "mouth_m": float(row.mouth_m), "hung_m": hung, "size": hung / HUNG_AT, "leg_m": maxf(LEG_AT * hung / HUNG_AT, LEG_LEAST_M), "turn": Basis(Vector3.UP, deg_to_rad(row.yaw_deg)),
			"note": int(row.note), "sets": String(row.sets), "lit": false, "rest": 0.0}
		bells.append(one)
		for side: float in [-1.0, 1.0]:
			stand_leg(one, side)


func stand_leg(bell: Dictionary, side: float) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = maxf(LEG_THICK * bell.size, 0.5)
	shape.height = bell.size
	holder.shape = shape
	body.add_child(holder)
	add_child(body)
	body.position = bell.at + bell.turn * Vector3(side * bell.leg_m, bell.size * 0.4, 0.0)


func foot(bell: Dictionary) -> Vector3:
	return bell.at + Vector3.UP * FOOT_UP_M


# The lamps of all bells that set this burn, and no others.
func light(sets: String) -> void:
	for bell in bells:
		bell.lit = bell.sets == sets
	lamps_changed.emit()


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	var now: Vector3 = _ball.ball_position()
	# A fast ball goes over a metre between two ticks. One that was put somewhere else came from nowhere.
	var from := _was if BallStep.rolled(_was, now, Tuning.RADIUS * 4.0) else now
	_was = now
	for i in bells.size():
		var bell := bells[i]
		bell.rest = maxf(0.0, bell.rest - delta)
		if bell.rest > 0.0:
			continue
		var at := to_global(foot(bell))
		if Geometry3D.get_closest_point_to_segment(at, from, now).distance_to(at) > Tuning.RADIUS + FOOT_WIDE * bell.mouth_m:
			continue
		var velocity: Vector3 = _ball.state.velocity
		if velocity.length() < 1.0:
			continue
		bell.rest = REST_S
		rung.emit(i, clampf(velocity.length() / HARD_AT, 0.15, 1.0), velocity.normalized())
