extends Node3D

# A giant pinball flipper beside the road. It never goes off by itself: the player sets it off with a jump or a boost
# while on the plate, pressed up to EARLY_S before counts too, or with a shot at the drum on its hinge. The bat then
# swings across the road ahead of the ball and throws every machine in its reach down the road, those near the tip the
# farthest, into whatever stands there. It lifts and goes back over the ball's head, so it is never in the ball's way.
# The node looks along the road: local +z is the way it throws, and the bat reaches to local -x.

const BallStep := preload("res://src/movement/ball_step.gd")
const Context := preload("res://src/core/context.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const FlipperView := preload("res://src/world/flipper_view.gd")

const LONG := FlipperView.LONG
const PLATE := FlipperView.PLATE
const PLATE_R := FlipperView.PLATE_R
const REST := FlipperView.REST
const STRIKE_S := FlipperView.STRIKE_S
# So long after a swing it is ready again.
const CYCLE_S := FlipperView.CYCLE_S
const EARLY_S := 0.16
const ON_PLATE_Y := 2.6
const ROOT_MPS := 30.0
const TIP_MPS := 52.0
const LIFT_MPS := 13.0
const DAMAGE := 24.0
const DOWN_S := 1.6
const REACH_Y := 5.0
# A ball that lies still in the bat's way is thrown along. One that rolls down the road gets speed along its own way.
const BALL_MPS := 16.0
const BALL_UP := 9.0
const BALL_GAIN_MPS := 8.0
const STILL_MPS := 2.0
# Anything heavier stands fast and takes no harm: bosses, giants, chests.
const HEAVIEST := 3.5
const MISSED := Vector2(0.0, -1.0)
const SWEEP_MAX_M := 8.0
const CHORD := 3
const NEAR_M := 60.0

signal swung(by_shot: bool)
signal threw(enemy: Node3D, count: int)

var view: FlipperView
var thrown := 0

var _ctx: Context
var _bat: StaticBody3D
var _t := INF
var _early := 0.0
var _on_plate := false
var _last := Vector3.INF
var _struck := {}
var _ball_struck := false


# `ctx_ref` and `dress` may be left out, then there is only the rule.
func setup(ctx_ref: Context, row: Dictionary, ground: Callable, dress: Callable) -> void:
	name = "FlipperRun"
	_ctx = ctx_ref
	top_level = true
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(row["way_deg"]))),
		Vector3(row["at"][0], ground.call(float(row["at"][0]), float(row["at"][1])), row["at"][1]))
	_build_bodies()
	if dress.is_valid():
		view = FlipperView.new()
		add_child(view)
		view.build(dress)
	if _ctx != null:
		SignalLifetime.listen(self, _ctx.events.jumped, func(_air: bool) -> void: press())
		SignalLifetime.listen(self, _ctx.events.boosted, func(_dir: Vector3) -> void: press())


func _build_bodies() -> void:
	var smooth := PhysicsMaterial.new()
	smooth.friction = 0.0
	var hinge := StaticBody3D.new()
	hinge.name = "Hinge"
	hinge.physics_material_override = smooth
	hinge.set_meta("on_shot", func(_bolt: Dictionary, _at: Vector3) -> void: swing(true))
	add_child(hinge)
	var tall := FlipperView.DRUM_Y + FlipperView.DRUM_R
	_round(hinge, FlipperView.ROOT_R, tall, Transform3D(Basis.IDENTITY, Vector3.UP * tall * 0.5))
	_round(hinge, FlipperView.DRUM_R, 1.2, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.UP * FlipperView.DRUM_Y))
	# Solid only at rest, when it lies along the road.
	_bat = StaticBody3D.new()
	_bat.name = "Bat"
	_bat.physics_material_override = smooth
	_bat.rotation.y = REST
	add_child(_bat)
	var bar := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(LONG, FlipperView.TALL, FlipperView.ROOT_R + FlipperView.TIP_R)
	bar.shape = box
	bar.position = Vector3(-LONG * 0.5, FlipperView.TALL * 0.5, 0.0)
	_bat.add_child(bar)


static func _round(body: StaticBody3D, radius: float, tall: float, at: Transform3D) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = tall
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)


# Where the bat points at `turn`: 0 is straight across the road, above zero down the road.
static func along(turn: float) -> Vector3:
	return Vector3(-cos(turn), 0.0, sin(turn))


static func throw_way(turn: float) -> Vector3:
	return Vector3(sin(turn), 0.0, cos(turn))


func ready_to_swing() -> bool:
	return _t >= CYCLE_S


# The player jumped or boosted.
func press() -> void:
	_early = EARLY_S
	if _on_plate:
		swing(false)


func swing(by_shot: bool) -> void:
	if not ready_to_swing():
		return
	_early = 0.0
	_t = 0.0
	thrown = 0
	_struck.clear()
	_ball_struck = false
	_bat.collision_layer = 0
	_sound(0, false)
	swung.emit(by_shot)


func _physics_process(delta: float) -> void:
	if _ctx != null and _ctx.player != null:
		step(delta, _ctx.player.shown_position(), _ctx.player.state.velocity)


func step(delta: float, ball: Vector3, velocity: Vector3) -> void:
	var into := global_transform.affine_inverse()
	var now := into * ball
	var was := into * _last if BallStep.rolled(_last, ball, SWEEP_MAX_M) else now
	_last = ball
	_feel_plate(was, now)
	_early = maxf(0.0, _early - delta)
	if _t < CYCLE_S:
		var from := FlipperView.turn_at(_t)
		_t += delta
		if _t - delta < STRIKE_S:
			_strike(from, FlipperView.turn_at(minf(_t, STRIKE_S)), now, into.basis * velocity)
	elif _bat.collision_layer == 0 and not _in_bat(now):
		_bat.collision_layer = 1
	if view != null and (now.length() < NEAR_M or _t < CYCLE_S + delta):
		view.pose(_t, _on_plate)


# The whole way of the step counts, so a fast ball or a blink does not skip the plate.
func _feel_plate(was: Vector3, now: Vector3) -> void:
	var at := Geometry3D.get_closest_point_to_segment(PLATE, Vector3(was.x, 0.0, was.z), Vector3(now.x, 0.0, now.z))
	_on_plate = at.distance_to(PLATE) < PLATE_R and minf(was.y, now.y) < ON_PLATE_Y
	if _on_plate and _early > 0.0:
		swing(false)


func _in_bat(at: Vector3) -> bool:
	var line := along(REST) * LONG
	return Geometry3D.get_closest_point_to_segment(Vector3(at.x, 0.0, at.z), Vector3.ZERO, line).distance_to(Vector3(at.x, 0.0, at.z)) < FlipperView.ROOT_R + 1.6


# Whether the bat passes over `at` between two turns, and where: x is the turn, y how far out (1 is the tip), below 0 for no.
static func meets(at: Vector3, wide: float, from: float, to: float) -> Vector2:
	var far := Vector2(at.x, at.z).length()
	if far > LONG + wide or far < 0.01 or at.y >= REACH_Y:
		return MISSED
	var turn := atan2(at.z, -at.x)
	var slack := asin(minf(1.0, (wide + FlipperView.TIP_R) / far))
	if turn < from - slack or turn > to + slack:
		return MISSED
	return Vector2(clampf(turn, from, to), minf(1.0, far / LONG))


func _strike(from: float, to: float, ball: Vector3, velocity: Vector3) -> void:
	if _ctx == null:
		return
	var hit := MISSED if _ball_struck else meets(ball, 1.0, from, to)
	if hit.y >= 0.0:
		_ball_struck = true
		var rolls := Vector3(velocity.x, 0.0, velocity.z)
		if rolls.length() < STILL_MPS:
			_ctx.player.add_velocity(global_basis * (throw_way(hit.x) * BALL_MPS + Vector3.UP * BALL_UP))
		elif rolls.z > 0.0:
			_ctx.player.add_velocity(global_basis * rolls.normalized() * BALL_GAIN_MPS)
	var into := global_transform.affine_inverse()
	@warning_ignore("unsafe_method_access")
	for body: Node3D in _ctx.spawner.nearest_enemies(global_position, LONG + 4.0, 40):
		var enemy := body as Enemy
		if enemy == null or enemy.weight > HEAVIEST or _struck.has(enemy.get_instance_id()):
			continue
		var met := meets(into * enemy.global_position, enemy.radius, from, to)
		if met.y >= 0.0:
			_struck[enemy.get_instance_id()] = true
			_throw(enemy, met.x, met.y)


func _throw(enemy: Enemy, turn: float, out: float) -> void:
	thrown += 1
	var way := global_basis * throw_way(turn)
	var speed := lerpf(ROOT_MPS, TIP_MPS, out) / sqrt(maxf(1.0, enemy.weight))
	enemy.redirect_knock(way, speed, LIFT_MPS)
	enemy.knockdown(DOWN_S, way, 0.01)
	enemy.note_hand()
	enemy.last_damage_source = "arena_flipper"
	var _dealt: Variant = enemy.take_damage(DAMAGE)
	_sound(thrown, thrown == CHORD)
	threw.emit(enemy, thrown)


# The swing itself is the low stroke; every machine on the bat sounds one step higher.
func _sound(rung: int, whole: bool) -> void:
	if _ctx == null or not "presentation" in _ctx.root:
		return
	var shown: Node = _ctx.root.get("presentation")
	var audio: Node = shown.get("audio") if shown != null else null
	if audio != null:
		@warning_ignore("unsafe_method_access")
		audio.flipper_struck(rung, global_position, whole)
