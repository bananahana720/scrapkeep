extends Node3D

# A machine without weapons that runs off when the ball comes in sight of it (runner_rows.gd). It has a pace of its own,
# never tied to the ball's: a ball that only rolls gains on it at first, one that keeps boosting always does. Each ram
# makes it leap ahead and run faster, and the third ends the chase. It wears a part in the open: the third ram knocks it
# off, a hook tears it off at once, and either way it flies to the ball. What it has given is kept with the park, so
# Continue pays nothing twice. At the end of its road it turns round, so one that was missed comes back.
# One thing at a time: it starts and is chased during an ordinary exchange of blows, but not during a named fight, a shop or
# a choice. The park's rival waits for its first run and while it is chased, it stops while the rival is there and nobody is
# after it, and it drives off for good when the Warden wakes.
# It has no body and never touches the ball: a ram costs no speed, and rolling on costs nothing.

const RunnerRows := preload("res://src/world/runner_rows.gd")
const Route := preload("res://src/world/route.gd")
const RunnerLook := preload("res://src/world/runner_look.gd")
const Parts := preload("res://src/build/parts.gd")
const Augments := preload("res://src/movement/augments.gd")

# Metres a second before the first ram, after it and after the second.
const PACE := [12.0, 16.0, 20.0]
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
const SEEN_THROUGH := 12
const PARK_S := 10.0
# So long after it bolts the player may still be making up their mind. Then a ball this near to it is after it; one that
# rolls on leaves it behind within seconds.
const DECIDE_S := 4.0
const CHASED_M := 70.0
# A ball this near will see it soon, so the rival leaves it the first turn, but only for so long.
const FIRST_M := 270.0
const FIRST_S := 14.0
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
const BITE_M := 1.5
# What is left of the part's size when it reaches the ball.
const LOOSE_SIZE := 0.5
const FLY_S := 0.55
const FLY_RISE := 2.5
const SOURCE := "runner"
const GIVEN := "runner:"

enum { STANDING, RUNNING, LEAVING, GONE }

var state := STANDING
var rams := 0
var pace: Array = PACE
var part_id := ""

var _ctx
var _row := {}
var _route: Route
var _at_m := 0.0
var _way := 1.0
var _rest := 0.0
var _leap := 0.0
var _ran_s := 0.0
var _waited := 0.0
var _left_s := 0.0
var _drop := 0.0
var _look: RunnerLook
var _part: StaticBody3D
var _piece: Node3D
var _flown := -1.0
var _from := Vector3.ZERO


static func rows_in(park: Dictionary) -> Array:
	return RunnerRows.of(String(park.get("map", "")))


func setup(ctx_ref, row: Dictionary, draw: bool) -> void:
	name = "Runner_" + String(row.id)
	top_level = true
	_ctx = ctx_ref
	_row = row
	_route = Route.new(RunnerRows.road(row))
	var given: Variant = _ctx.given.left_of(GIVEN + String(row.id), 0)
	if given is bool:
		state = GONE
		return
	rams = int(given)
	_wear()
	_look = RunnerLook.new()
	add_child(_look)
	_look.setup(_ctx, row, part_id, draw)
	_ctx.events.harpoon_bit.connect(_on_hooked)
	_ctx.events.warden_engaged.connect(_on_warden_woke)
	global_position = _on_road()
	global_basis = _facing()
	_part.global_position = _look.seat()


# Runs from this many metres along its road on.
func set_off(metres: float) -> void:
	state = RUNNING
	_at_m = metres
	global_position = _on_road()
	global_basis = _facing()


func _physics_process(delta: float) -> void:
	if not _ctx.flow.in_stage():
		return
	var ball: Vector3 = _ctx.player.shown_position()
	var before := global_position
	match state:
		STANDING:
			if ball.distance_to(global_position) < FIRST_M:
				_waited += delta
			if ball.distance_to(global_position) < SIGHT_M and _calm_moment() and _in_front() and _sees(ball):
				state = RUNNING
				_ran_s = 0.0
			_feel(ball)
		RUNNING:
			_ran_s += delta
			_run(delta, pace[rams])
			_feel(ball)
			if state == RUNNING and _drop == 0.0 and _ctx.root.world.rogue != null and not chased():
				state = STANDING
		LEAVING:
			_left_s += delta
			_run(delta, AWAY_MPS)
			if _left_s > AWAY_LEAST_S and (ball.distance_to(global_position) > AWAY_M or not _sees(ball)) or _left_s > AWAY_MOST_S:
				state = GONE
				visible = false
				if _part != null and _flown < 0.0:
					_part.queue_free()
					_part = null
	if state != GONE:
		_look.step(delta, global_position - before, ball)
	if _flown >= 0.0:
		_fly(delta)
	elif _part != null:
		_part.global_position = _look.seat()


func chased() -> bool:
	return state == RUNNING and (_ran_s < DECIDE_S or _ctx.player.shown_position().distance_to(global_position) < CHASED_M)


# The park's rival comes neither while it is chased nor just before the ball sees it for the first time.
func has_the_road() -> bool:
	if chased():
		return true
	return state == STANDING and _ran_s == 0.0 and rams == 0 and _waited < FIRST_S and _ctx.flow.sealed \
		and _ctx.player.shown_position().distance_to(global_position) < FIRST_M


func _calm_moment() -> bool:
	return _ctx.run.stage_time >= PARK_S and _ctx.flow.sealed and _ctx.root.world.rogue == null \
		and not _ctx.screen_busy.taken_up() and not _ctx.flow.start_pick_open()


# A ball that has rolled past it would not see it go: it waits until that ball comes back.
func _in_front() -> bool:
	var ball: Vector3 = _ctx.player.shown_position()
	return _ctx.player.planar_velocity().dot(global_position - ball) >= 0.0


func _on_warden_woke(_stage: int) -> void:
	if state == STANDING or state == RUNNING:
		state = LEAVING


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
	_look.jolt(ball)
	if rams == RAMS:
		_come_off()
		return
	_ctx.given.take(GIVEN + String(_row.id), rams)
	if rams == 1:
		_ctx.run.add_scrap(SCRAP, global_position)
	else:
		_ctx.build.job_paid(ball)


func _wear() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_ctx.run.run_seed, _ctx.run.stage, _row.id])
	part_id = Parts.roll(rng, _row.rarities, _ctx.run.class_id(), _ctx.run.parts, 1)[0]
	# The hook finds it like any marked hook point and tears it off like any worn part. The ball never meets it.
	var bite := StaticBody3D.new()
	bite.name = "WornPart"
	bite.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	bite.collision_mask = 0
	for group in [Augments.WORLD_ANCHOR_GROUP, Augments.WORN_GROUP]:
		bite.add_to_group(group)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = BITE_M
	bite.add_child(shape)
	add_child(bite)
	bite.top_level = true
	_part = bite


func _on_hooked(bitten: Node3D, _at: Vector3) -> void:
	if _part != null and bitten == _part and _flown < 0.0:
		_come_off()


func _come_off() -> void:
	state = LEAVING
	_flown = 0.0
	_part.remove_from_group(Augments.WORN_GROUP)
	_part.remove_from_group(Augments.WORLD_ANCHOR_GROUP)
	_part.collision_layer = 0
	_from = _look.seat()
	_piece = _look.let_go()
	if _piece != null:
		_part.add_child(_piece)


func _fly(delta: float) -> void:
	_flown += delta
	var t := minf(_flown / FLY_S, 1.0)
	_part.global_position = _from.lerp(_ctx.build.arrival_point(part_id), t * t) + Vector3.UP * sin(t * PI) * FLY_RISE
	if _piece != null:
		_piece.scale = Vector3.ONE * lerpf(1.0, LOOSE_SIZE, t)
	if t < 1.0:
		return
	_flown = -1.0
	_part.queue_free()
	_part = null
	_ctx.given.take(GIVEN + String(_row.id))
	_ctx.run.add_part(part_id, SOURCE)


# What the ball can break hides little: it is low, or an open frame.
func _sees(ball: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(ball + Vector3.UP * EYE_M, global_position + Vector3.UP * EYE_M, 1)
	for i in SEEN_THROUGH:
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return true
		if not hit.collider.has_meta("destructible_id"):
			return false
		ray.exclude = ray.exclude + [hit.rid]
	return false
