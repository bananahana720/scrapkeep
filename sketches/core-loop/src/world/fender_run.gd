extends Node3D

# Pinball without a wall. A drum has no body: the ball rolls through its place, the drum leaps out of the way, and the
# ball is kicked off to the side it was hit on. Every push goes through player.shove, which never takes speed.
# A struck drum keeps its flag up. When all of them are up, the field throws its cogs ahead of the ball, once.

const BallStep := preload("res://src/movement/ball_step.gd")
const FenderView := preload("res://src/world/fender_view.gd")

const DRUM_R := 1.7
const BALL_R := 1.0
const TALL_M := 7.0
const HIT_MPS := 5.0
# The ball has to leave a drum by this much before the same drum answers again.
const LEAVE_M := 1.6
const SWEEP_MAX_M := 8.0
# Sideways, as a share of the ball's speed. Small enough that a player who steers against it wins before the next drum.
const SIDE_SHARE := 0.16
const LIFT_MPS := 4.0
# Along the ball's own way. Full up to EASY_MPS, nothing from TOP_MPS on, so drums cannot be milked for speed.
const GAIN_MPS := 5.0
const EASY_MPS := 34.0
const TOP_MPS := 48.0
const GIVEN := "fenders/"

var view: FenderView
var paid := false

var _ctx
var _row := {}
var _feet: Array[Vector3] = []
var _flags: Array[bool] = []
var _inside: Array[bool] = []
var _last := Vector3.INF


# `ctx_ref` may be null: the rules need only the ground. `dress` hands out the world's material by name; without
# one nothing is drawn.
func setup(ctx_ref, row: Dictionary, ground: Callable, dress: Callable) -> void:
	name = "FenderRun"
	top_level = true
	transform = Transform3D.IDENTITY
	_ctx = ctx_ref
	_row = row
	var places: Array = row["drums"].duplicate()
	var leaning := {}
	if row.has("sign"):
		places.append(row["sign"]["at"])
		leaning[places.size() - 1] = _toward(row["sign"])
	for place: Array in places:
		_feet.append(Vector3(place[0], ground.call(float(place[0]), float(place[1])), place[1]))
		_flags.append(false)
		_inside.append(false)
	if dress.is_valid():
		view = FenderView.new()
		add_child(view)
		view.build(_feet, leaning, dress)
	if _given() != null and _given().taken(GIVEN + String(row["id"])):
		_stand_won()


func _given() -> Variant:
	return _ctx.get("given") if _ctx != null else null


# A continued run finds the field it has won with every flag up.
func _stand_won() -> void:
	paid = true
	for i in count():
		_flags[i] = true
	if view != null:
		view.stand_won()


static func _toward(sign_row: Dictionary) -> Vector3:
	return Vector3(sign_row["toward"][0] - sign_row["at"][0], 0.0, sign_row["toward"][1] - sign_row["at"][1]).normalized()


func count() -> int:
	return _row["drums"].size()


func foot(i: int) -> Vector3:
	return _feet[i]


func flag_up(i: int) -> bool:
	return _flags[i]


func flags_up() -> int:
	return _flags.count(true)


# As on the first visit: every flag down, the cogs still to be won.
func stand_up() -> void:
	_flags.fill(false)
	_inside.fill(false)
	_last = Vector3.INF
	paid = false
	if view != null:
		view.stand_up()


func _physics_process(delta: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	step(delta, _ctx.player.shown_position(), _ctx.player.state.velocity)


# One tick. Returns the drums struck in it.
func step(delta: float, ball: Vector3, velocity: Vector3) -> Array[int]:
	var from := _last if BallStep.rolled(_last, ball, SWEEP_MAX_M) else ball
	_last = ball
	var struck: Array[int] = []
	for i in _feet.size():
		var at := _feet[i]
		var near := _nearest(at, from, ball)
		var gap := Vector2(near.x - at.x, near.z - at.z).length()
		var level := near.y > at.y - 1.0 and near.y < at.y + TALL_M
		if _inside[i]:
			_inside[i] = level and gap <= DRUM_R + BALL_R + LEAVE_M
		elif level and gap <= DRUM_R + BALL_R and Vector2(velocity.x, velocity.z).length() >= HIT_MPS:
			_inside[i] = true
			_strike(i, near, ball, velocity)
			struck.append(i)
	if view != null:
		view.step(delta, _eye())
	return struck


# On the level: a ball in the air strikes the drum where it passes it, not at its foot.
static func _nearest(at: Vector3, from: Vector3, to: Vector3) -> Vector3:
	var way := Vector2(to.x - from.x, to.z - from.z)
	var t := 1.0
	if way.length_squared() > 0.000001:
		t = clampf(Vector2(at.x - from.x, at.z - from.z).dot(way) / way.length_squared(), 0.0, 1.0)
	return from.lerp(to, t)


# What a drum does to a ball moving at `velocity` past `near`: aside, on, and a little up.
static func kick(at: Vector3, near: Vector3, velocity: Vector3) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var way := flat / maxf(speed, 0.001)
	var side := Vector3(near.x - at.x, 0.0, near.z - at.z) / (DRUM_R + BALL_R)
	side -= way * side.dot(way)
	return side.limit_length(1.0) * SIDE_SHARE * speed + way * GAIN_MPS * clampf((TOP_MPS - speed) / (TOP_MPS - EASY_MPS), 0.0, 1.0) + Vector3.UP * LIFT_MPS


func _strike(i: int, near: Vector3, ball: Vector3, velocity: Vector3) -> void:
	var counts := i < count()
	var fresh := counts and not _flags[i]
	if fresh:
		_flags[i] = true
	var whole := fresh and flags_up() == count()
	_sound(i, whole)
	if _ctx != null:
		_ctx.player.shove(kick(_feet[i], near, velocity))
	if view != null:
		view.strike(i, _feet[i] - near, velocity, _flags[i])
	if whole and not paid:
		paid = true
		_pay(ball, velocity)


func _pay(ball: Vector3, velocity: Vector3) -> void:
	if _ctx == null:
		return
	var way := Vector3(velocity.x, 0.0, velocity.z).normalized()
	if _given() != null:
		_given().take(GIVEN + String(_row["id"]))
	var reach: Array = _row["throw_m"]
	_ctx.build.scrap.drop_cogs_line(ball + way * float(reach[0]), way, float(reach[1]) - float(reach[0]), int(_row["cogs"]))
	if view != null:
		view.cheer()


# Each new flag sounds one step higher. A drum struck again answers with the step the field has reached.
func _sound(i: int, whole: bool) -> void:
	var presentation = _ctx.root.get("presentation") if _ctx != null else null
	if presentation != null and presentation.audio != null:
		presentation.audio.fender_struck(maxi(0, flags_up() - 1), _feet[i] + Vector3.UP * 2.0, whole)


func _eye() -> Vector3:
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	return lens.global_position if lens != null else Vector3.INF
