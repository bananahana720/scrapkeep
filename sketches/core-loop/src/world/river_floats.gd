extends Node3D

# Mooring floats that the river brings up with the ball on its way over the dam. The water gives grip to the side there, so
# the player steers from one to the next and rams them, or shoots them. Each one makes the water throw the ball GAIN_MPS
# faster across the top, and it keeps that speed into the next park. Nothing here touches the ball: a float gives way.

const Context := preload("res://src/core/context.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const FloatsView := preload("res://src/world/river_floats_view.gd")
const BallStep := preload("res://src/movement/ball_step.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

const GAIN_MPS := 5.0
# Nobody gets one for holding on straight: each lies farther aside than MEETS_M.
# Heights over the foot of the dam, and how far to the side of where the water took the ball.
const HIGH_M: Array[float] = [42.0, 62.0, 82.0, 102.0, 122.0]
const ASIDE_M: Array[float] = [6.0, 11.0, 5.0, 11.0, 5.0]
const COUNT := 5
const WIDEST_M := 22.0
# From the middle of the ball to the middle of a float that still counts as a hit.
const MEETS_M := 3.9
# A float is solid to shots only while the ball is farther from it than this.
const CLEAR_M := 9.0
const SWEEP_MAX_M := 8.0
const SHOT_PUSH_MPS := 20.0

signal struck(index: int, count: int)

var view: FloatsView
var hits := 0
var spots: Array[Vector3] = []

var _ctx: Context
var _bodies: Array[StaticBody3D] = []
var _gone := PackedByteArray()
var _last := Vector3.INF


# `dress` may be left out, then there is only the rule.
func setup(ctx_ref: Context, dress: Callable) -> void:
	name = "RiverFloats"
	_ctx = ctx_ref
	top_level = true
	for i in COUNT:
		var body := StaticBody3D.new()
		body.collision_layer = 0
		var ball := CollisionShape3D.new()
		var round_shape := SphereShape3D.new()
		round_shape.radius = FloatsView.WIDE
		ball.shape = round_shape
		body.add_child(ball)
		body.set_meta("on_shot", func(bolt: Dictionary, _at: Vector3) -> void:
			var way: Vector3 = bolt.get("dir", Vector3.BACK)
			_strike(i, way * SHOT_PUSH_MPS))
		add_child(body)
		_bodies.append(body)
	if dress.is_valid():
		view = FloatsView.new()
		add_child(view)
		view.build(dress, COUNT)
	SignalLifetime.listen(self, _ctx.blast, _on_blast)


# The float a player who takes them all goes for next, or INF.
func next_float(from: Vector3) -> Vector3:
	for i in spots.size():
		if _gone[i] == 0 and spots[i].y > from.y:
			return spots[i]
	return Vector3.INF


func _river() -> DamRide:
	@warning_ignore("unsafe_method_access")
	var ride: RefCounted = _ctx.flow.river()
	return ride as DamRide


func _physics_process(delta: float) -> void:
	var ride := _river()
	if ride == null or not ride.climbs():
		if not spots.is_empty():
			_clear()
	elif ride.carrying():
		step(ride, _ctx.player.shown_position(), _ctx.player.state.velocity)
	elif _last.is_finite():
		_rest()
	if view != null and not spots.is_empty():
		view.step(delta)


func step(ride: DamRide, ball: Vector3, velocity: Vector3) -> void:
	if spots.is_empty():
		_bring(ride, ball)
	var was := _last if BallStep.rolled(_last, ball, SWEEP_MAX_M) else ball
	_last = ball
	for i in COUNT:
		if _gone[i] == 1:
			continue
		if Geometry3D.get_closest_point_to_segment(spots[i], was, ball).distance_to(spots[i]) <= MEETS_M:
			_strike(i, velocity)
		else:
			_bodies[i].collision_layer = int(ball.distance_to(spots[i]) > CLEAR_M)


# They come toward the middle of the river, so none lies near a bank.
func _bring(ride: DamRide, ball: Vector3) -> void:
	hits = 0
	var _all := _gone.resize(COUNT)
	_gone.fill(0)
	var middle := clampf(ball.x - ride.foot.x, -WIDEST_M, WIDEST_M)
	var side := -1.0 if middle > 0.0 else 1.0
	for i in COUNT:
		spots.append(ride.foot + Vector3(middle + side * ASIDE_M[i], HIGH_M[i], ride.bend))
		_bodies[i].global_position = spots[i]
	if view != null:
		view.bring(spots)


func _clear() -> void:
	spots.clear()
	if view != null:
		view.hide()
	_rest()


# The water has let go of the ball: nothing of the floats is solid until it has the ball again.
func _rest() -> void:
	_last = Vector3.INF
	for body in _bodies:
		body.collision_layer = 0


func _on_blast(at: Vector3, radius: float) -> void:
	for i in spots.size():
		if spots[i].distance_to(at) <= radius + FloatsView.WIDE:
			_strike(i, (spots[i] - at).normalized() * SHOT_PUSH_MPS)


func _strike(i: int, push: Vector3) -> void:
	var ride := _river()
	if ride == null or i >= spots.size() or _gone[i] == 1:
		return
	_gone[i] = 1
	_bodies[i].set_deferred("collision_layer", 0)
	hits += 1
	ride.gain += GAIN_MPS
	struck.emit(i, hits)
	if view != null:
		view.fling(i, push)
	_sound()


# Every float sounds one step higher, and the last one brings the chord.
func _sound() -> void:
	if not "presentation" in _ctx.root:
		return
	var shown: Node = _ctx.root.get("presentation")
	var audio: Node = shown.get("audio") if shown != null else null
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.flipper_struck(hits, _last if _last.is_finite() else global_position, hits == COUNT)
