extends Node3D

# The leaves in the drum's outlet. They lie flush in the floor and swing up one after the other round a hinge on their
# inner side until they lean outward, a steep bank for whoever rolls at them. So no ball leaves by accident while the
# pump runs. The water first foams at a leaf's sill. It rises only while the ball is so far off that it stands before
# the ball could arrive. A slow ball turns back at a leaf. A fast one knocks it flat and rolls on over it. If the ball
# does get out they all drop, away from the drum.
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const COUNT := 6
const WIDTH := 8.5
# Raised, the leaf stands 3 m high: it holds a ball, and the lens behind it looks over it.
const LENGTH := 3.2
# Measured from the pump's middle: the hinge line, and where the first leaf begins.
const HINGE := 34.0
const FIRST := -35.0
const RAISED := deg_to_rad(68.0)
# The upper face of the leaf along its length, and how thick it is.
const FACE: Array[Vector2] = [Vector2(0.0, 0.016), Vector2(0.8, -0.05), Vector2(1.6, -0.064), Vector2(2.4, -0.05), Vector2(3.2, 0.016)]
const THICK := 0.34
# A leaf's own directions: X along the outlet, -Z out of the drum.
const FACING := Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(-1.0, 0.0, 0.0))
const CLEAR := 25.0
const SPARE := 8.0
const WARN := 0.5
const RISE := 0.6
const DROP := 0.45
const APART := 0.18
# A ball this far past the hinges is behind the standing leaves and has left, also one that rolls back down from the ramp:
# a leaf would hold it out there. It is back once it is well inside.
const LEFT := 1.5
const BACK := 8.0
# A ball that meets a leaf squarely with this much speed knocks it flat. The leaf gives way this many ticks before the
# touch, so the ball never feels it.
const KNOCK := 14.0
const AHEAD := 2.0
# The leaf the water meets first is torn open. The one on either side is pushed flat with it, the others follow.
const TORN := 4
const REST_AFTER := 1.0

signal foams(at: Vector3)
signal stands(at: Vector3)
signal falls(at: Vector3)

class Flap extends RefCounted:
	var body: AnimatableBody3D
	var shapes: Array[CollisionShape3D] = []
	var warned := 0.0
	var up := 0.0
	var rising := false
	var _solid := false

	func foam() -> float:
		return clampf(warned / WARN, 0.0, 1.0) if up < 1.0 else 0.0

	func solid(on: bool) -> void:
		if on == _solid:
			return
		_solid = on
		for shape in shapes:
			shape.set_deferred("disabled", not on)

var flaps: Array[Flap] = []
var torn := false
var _out := false
var _wait := 0.0


func _init() -> void:
	name = "FlumeGate"
	for i in COUNT:
		var flap := Flap.new()
		flap.body = AnimatableBody3D.new()
		flap.body.sync_to_physics = false
		flap.body.collision_layer = Augments.WORLD_MASK
		flap.body.collision_mask = 0
		flap.body.transform = Transform3D(FACING, Vector3(HINGE, 0.0, FIRST + WIDTH * (i + 0.5)))
		for n in FACE.size() - 1:
			var slab := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for edge: Vector2 in [FACE[n], FACE[n + 1]]:
				for side: float in [-WIDTH * 0.5, WIDTH * 0.5]:
					points.append(Vector3(side, edge.y, -edge.x))
					points.append(Vector3(side, edge.y - THICK, -edge.x))
			slab.points = points
			var shape := CollisionShape3D.new()
			shape.shape = slab
			shape.disabled = true
			flap.shapes.append(shape)
			flap.body.add_child(shape)
		add_child(flap.body)
		flaps.append(flap)


func shut() -> bool:
	return flaps.all(func(flap: Flap) -> bool: return flap.up >= 1.0)


# True while a leaf swings through the picture.
func crosses(view: Camera3D) -> bool:
	return flaps.any(func(flap: Flap) -> bool:
		return flap.up > 0.0 and flap.up < 1.0 \
				and view.is_position_in_frustum(flap.body.to_global(Vector3(0.0, 0.0, -LENGTH * 0.5))))


# How far the ball is from the floor a flap sweeps.
static func gap(index: int, ball: Vector3) -> float:
	var near := Vector2(clampf(ball.x, HINGE, HINGE + LENGTH),
			clampf(ball.z, FIRST + WIDTH * index, FIRST + WIDTH * (index + 1)))
	return near.distance_to(Vector2(ball.x, ball.z))


static func _free(index: int, ball: Vector3, speed: float) -> bool:
	return gap(index, ball) >= maxf(CLEAR, speed * RISE + SPARE)


# `ball` is measured from the pump's middle. `hold` is true while the fight runs and the player lives.
func step(dt: float, ball: Vector3, motion: Vector3, hold: bool) -> void:
	if torn:
		return
	_out = ball.x > HINGE + (LENGTH - BACK if _out else LEFT)
	_wait = maxf(0.0, _wait - dt)
	var speed := Vector2(motion.x, motion.z).length()
	for i in COUNT:
		var flap := flaps[i]
		if not hold or _out:
			flap.warned = 0.0
			flap.rising = false
			flap.up = maxf(0.0, flap.up - dt / DROP)
		elif flap.rising:
			var before := flap.up
			flap.up = minf(1.0, flap.up + dt / RISE)
			if before < 1.0 and flap.up >= 1.0:
				stands.emit(to_global(flap.body.position))
		elif not _free(i, ball, speed) or flap.up > 0.0:
			flap.warned = 0.0
			flap.up = maxf(0.0, flap.up - dt / DROP)
		elif flap.warned > 0.0:
			flap.warned += dt
			flap.rising = flap.warned >= WARN
		elif _wait <= 0.0:
			_wait = APART
			flap.warned = dt
			foams.emit(to_global(flap.body.position))
		_press(i, ball, motion, dt)
		_pose(flap)


# A leaf in the way of a fast ball lies down under it, as far as the ball has come.
func _press(index: int, ball: Vector3, motion: Vector3, dt: float) -> void:
	var flap := flaps[index]
	if flap.up <= 0.0 or not _meets(index, ball, motion):
		return
	var lean := RAISED * smoothstep(0.0, 1.0, flap.up)
	if flap.rising and motion.dot(Vector3(sin(lean), -cos(lean), 0.0)) < KNOCK:
		return
	var under := _under(ball + motion * dt * AHEAD, lean)
	if under >= lean:
		return
	if flap.rising:
		flap.rising = false
		falls.emit(to_global(flap.body.position))
	flap.up = 0.5 - sin(asin(1.0 - 2.0 * under / RAISED) / 3.0)


# Whether the ball crosses this leaf's width on its way out.
static func _meets(index: int, ball: Vector3, motion: Vector3) -> bool:
	var left := clampf((HINGE + LENGTH - ball.x) / maxf(motion.x, 1.0), 0.0, 0.5)
	var goal := ball.z + motion.z * left
	return maxf(ball.z, goal) + Tuning.RADIUS > FIRST + WIDTH * index \
			and minf(ball.z, goal) - Tuning.RADIUS < FIRST + WIDTH * (index + 1)


# How far a leaf can still lean up with the ball on its upper side, or `lean` where the ball does not reach it.
static func _under(ball: Vector3, lean: float) -> float:
	var from := Vector2(ball.x - HINGE, ball.y)
	var far := from.length()
	if from.angle() < lean or far > LENGTH + Tuning.RADIUS:
		return lean
	return clampf(from.angle() - asin(minf(1.0, Tuning.RADIUS / far)), 0.0, lean)


func _pose(flap: Flap) -> void:
	_lean(RAISED * smoothstep(0.0, 1.0, flap.up), flap)
	# Flush with the floor or falling, it is no obstacle.
	flap.solid(flap.rising)


func _lean(angle: float, flap: Flap) -> void:
	flap.body.basis = FACING * Basis(Vector3.RIGHT, angle)


# The water takes the gate with it. From here on the outlet is the way out.
func tear() -> void:
	torn = true
	for i in COUNT:
		var flap := flaps[i]
		flap.warned = 0.0
		flap.solid(false)
		if i == TORN and flap.up > 0.0:
			continue
		var fall := flap.body.create_tween()
		if absi(i - TORN) > 1:
			fall.tween_interval(REST_AFTER)
		fall.tween_method(_lean.bind(flap), RAISED * smoothstep(0.0, 1.0, flap.up), 0.0, DROP) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
