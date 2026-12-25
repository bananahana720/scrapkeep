extends Node3D

# A machine without weapons that runs off when the ball comes in sight of it (runner_rows.gd). It has a pace of its own,
# never tied to the ball's: a ball that keeps boosting always gains on it. Each ram makes it leap ahead and run faster,
# and the third ends the chase. At the end of its road it turns round, so one that was missed comes back.
# It has no body and never touches the ball: a ram costs no speed, and rolling on costs nothing.

const RunnerRows := preload("res://src/world/runner_rows.gd")
const Route := preload("res://src/world/route.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

# Metres a second before the first ram, after it and after the second.
const PACE := [16.0, 19.0, 22.0]
const RAMS := 3
const RAM_M := 4.0
const RAM_UP_M := 4.0
const RAM_REST_S := 1.0
# A ram frightens it: it gains this much road in this time, then settles into its next pace.
const LEAP_M := 36.0
const LEAP_S := 1.8
const HOP_S := 0.5
const HOP_M := 1.6
const SCRAP := 8
const SIGHT_M := 125.0
const EYE_M := 2.5
# Bends are rounded: the machine keeps to the middle of the stretch of road this far behind and ahead of it.
const ROUND_M := 9.0
const TURN_RATE := 6.0
const FALL := 26.0
const SNAP_M := 0.6
# Beaten, it drives off and is gone once nobody can see it.
const AWAY_MPS := 40.0
const AWAY_LEAST_S := 1.5
const AWAY_MOST_S := 8.0
const AWAY_M := 160.0

enum { STANDING, RUNNING, LEAVING, GONE }

var state := STANDING
var rams := 0
var pace: Array = PACE

var _ctx
var _row := {}
var _draw := false
var _route: Route
var _at_m := 0.0
var _way := 1.0
var _rest := 0.0
var _leap := 0.0
var _left_s := 0.0
var _drop := 0.0


static func rows_in(park: Dictionary) -> Array:
	return RunnerRows.of(String(park.get("map", "")))


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Runner_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_row = row
	_draw = draw
	_route = Route.new(RunnerRows.road(row))
	if draw:
		_build()
	global_position = _on_road()
	global_basis = _facing()


# Runs from this many metres along its road on.
func set_off(metres: float) -> void:
	state = RUNNING
	_at_m = metres
	global_position = _on_road()
	global_basis = _facing()


func _physics_process(delta: float) -> void:
	if state == GONE or not _ctx.flow.in_stage():
		return
	var ball: Vector3 = _ctx.player.shown_position()
	match state:
		STANDING:
			if ball.distance_to(global_position) < SIGHT_M and _sees(ball):
				state = RUNNING
			_feel(ball)
		RUNNING:
			_run(delta, pace[rams])
			_feel(ball)
		LEAVING:
			_left_s += delta
			_run(delta, AWAY_MPS)
			if _left_s > AWAY_LEAST_S and (ball.distance_to(global_position) > AWAY_M or not _sees(ball)) or _left_s > AWAY_MOST_S:
				state = GONE
				visible = false


func _run(delta: float, speed: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	if _leap > 0.0:
		speed += LEAP_M * 2.0 / LEAP_S * _leap / LEAP_S
		_leap = maxf(0.0, _leap - delta)
	_at_m += _way * speed * delta
	if _way > 0.0 and _at_m >= _route.total or _way < 0.0 and _at_m <= _route.lengths[int(_row.home)]:
		_way = -_way
	var to := _on_road()
	if global_position.y - to.y > SNAP_M:
		_drop += FALL * delta
		to.y = maxf(to.y, global_position.y - _drop * delta)
	else:
		_drop = 0.0
	global_position = to
	global_basis = global_basis.slerp(_facing(), 1.0 - exp(-TURN_RATE * delta)).orthonormalized()


func _on_road() -> Vector3:
	var at := (_route.at(_at_m - ROUND_M) + _route.at(_at_m) * 2.0 + _route.at(_at_m + ROUND_M)) * 0.25
	var hop := clampf((LEAP_S - _leap) / HOP_S, 0.0, 1.0)
	return _ctx.terrain.drop_point(at.x, at.y, sin(PI * hop) * HOP_M if _leap > 0.0 else 0.0)


func _facing() -> Basis:
	var way := (_route.at(_at_m + ROUND_M) - _route.at(_at_m - ROUND_M)) * _way
	return Basis.looking_at(Vector3(way.x, 0.0, way.y)) if way.length() > 0.1 else global_basis


func _feel(ball: Vector3) -> void:
	var away := ball - global_position
	if _rest > 0.0 or absf(away.y) > RAM_UP_M or Vector2(away.x, away.z).length() > RAM_M:
		return
	state = RUNNING
	rams += 1
	_rest = RAM_REST_S
	_leap = LEAP_S
	match rams:
		1:
			_ctx.run.add_scrap(SCRAP, global_position)
		2:
			_ctx.build.job_paid(ball)
		RAMS:
			state = LEAVING


func _sees(ball: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(ball + Vector3.UP * EYE_M, global_position + Vector3.UP * EYE_M, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _build() -> void:
	var body := (load(String(_row.body)) as PackedScene).instantiate() as Node3D
	body.scale = Vector3.ONE * float(_row.size)
	body.position.y = float(_row.lift)
	ClearViewProps.mark(body)
	add_child(body)
