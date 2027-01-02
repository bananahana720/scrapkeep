extends RefCounted

# The last way out for a ball that solid bodies hold fast: under a low deck, in a corner that closes. The player has pushed
# for STUCK_S, two clearly different ways have failed, and nothing gives. The ball is then set down, at rest, on the last
# place it rolled over freely, as a ball that fell out of a park is: the picture closes first (fall_watch.gd). In an arena
# it stays open. A ball that comes loose meanwhile is left where it is. step() is all there is to call, once a physics tick.
# It asks what it sees and never what it is told: a push into a wall proves nothing while there is a way beside it that
# was not tried, and a push over free ground that goes nowhere proves that the ball is held.
# A ball that creeps about in a gap it cannot leave is held as well: Pen counts by the area it stays in.

const STILL_M := 0.5
const STUCK_S := 4.0
# A way has failed when the last stretch this long of pushing it gained less than a ball that is only slow would have.
const TRIED_S := 0.75
const CREEP_MPS := STILL_M / STUCK_S
# Two pushes less than 60 degrees apart are the same way.
const SAME_WAY := 0.5
# A boost with no key held pushes ahead for this long.
const BOOST_S := 0.5
const LOOK_AGAIN_S := 0.5

# How far a way has to be free to be one, and how a slope the ball could climb is told from a wall.
const WAY_M := 1.0
const WAYS := 16
const CLIMBS: Array[float] = [0.0, 0.35, 0.7]
const TRIED_WAY := 0.7
# Three ways that failed all round, with no more than 225 degrees between any two neighbours, prove it too, though the
# player never tried the free one. In a corner a ball can roll out of, ways that far round do not all fail. Three keys
# leave 180 degrees, a stick turned by a third each time 120.
const ROUND := 3
const ROUND_OPEN := deg_to_rad(225.0)
# Where a jump would bring the ball out, the player gets this much longer to think of it. It is out when it can go up this
# far at least and then this far to a side.
const JUMP_S := 3.0
const JUMP_UP_M := 1.0
const JUMP_OUT_M := 3.0
# The ball in its own seat touches what it lies on, so the look around is taken with a slightly smaller one.
const LOOK_M := -0.1
const ROOF_M := 0.25

const AWAY_M := 3.0
const ROLLING_MPS := 3.0
const NOTE_EVERY_S := 0.25
const APART_M := 2.0
const PLACES := 16
const FIRM_UP := 0.94
const FIRM_M := 0.45
const ROOM_M := 0.3
const SEAT_M := 0.02
# A floor that lies higher or lower than this is another place.
const SAME_M := 0.1
# More than any ball rolls in a tick: it was put somewhere else.
const JUMP_M := 3.0

var _last := Vector3.INF
var _last_tick := -2
var _where := Vector2i.ZERO
var _still_at := Vector3.INF
var _pushed_s := 0.0
var _look_s := 0.0
# Where the ball lies held and the ways that failed, while the picture closes over it: {"from", "failed"}.
var _going := {}
var _boost_s := 0.0
var _pen := Pen.new()
# Every way pushed since the ball last moved, and the stretch it is pushed now: {"way", "s", "gain", "failed"}.
var _tries: Array[Dictionary] = []
# Where the ball rolled freely, the last one last: {"at", "floor", "lay"}.
var _places: Array[Dictionary] = []
var _note_s := 0.0
var _hp := INF


# True on the tick the ball was set free.
func step(delta: float, ctx) -> bool:
	var player = ctx.player
	var ball: Vector3 = player.ball_position()
	if not ball.is_finite():
		return false
	var moved := _follow(ctx, ball)
	_note(delta, ctx, ball)
	if not _going.is_empty():
		var still: bool = not _pen.left(ball) and player.state.planar_speed() < Pen.SLOW_MPS if _going.pen \
			else ball.distance_to(_going.from) < STILL_M and _wedged(ctx, ball, _going.failed)
		if still and not _held(ctx):
			return _go(ctx, ball)
		_going = {}
		return false
	var way := _push_way(delta, player)
	if way == Vector3.ZERO:
		return false
	if _held(ctx):
		_forget()
	_pen.step(delta, player, ball, way, moved)
	if _pen.due() and _all_round(_pen.failed()) and (_pen.waited() or not Look.new(player, Pen.MOVING_M).moving_at(ball)) \
			and not (_pen.pushed_s < Pen.PENNED_S + JUMP_S and _jumps_out(player, ball)) and not _pushed(ctx, ball) and _way_out(ctx, ball, _pen.from).is_finite():
		_going = {"from": ball, "failed": _pen.failed(), "pen": true}
		return _go(ctx, ball)
	if _tries.is_empty() or ball.distance_to(_still_at) >= STILL_M:
		_begin_again()
		_still_at = ball
	_pushed_s += delta
	_try(way, delta, moved.dot(way))
	if _pushed_s < STUCK_S or _pushed_s < _look_s:
		return false
	var failed := _tries.filter(func(one: Dictionary) -> bool: return one.failed)
	if failed.size() < 2:
		return false
	_look_s = _pushed_s + LOOK_AGAIN_S
	if not _wedged(ctx, ball, failed):
		return false
	if _pushed_s < STUCK_S + JUMP_S and _jumps_out(player, ball):
		return false
	# A gate opens and a lift goes by itself, and who waits there is not taken away from it.
	if not _pen.waited() and Look.new(player, Pen.MOVING_M).carried_at(ball):
		return false
	if not _way_out(ctx, ball).is_finite():
		return false
	_going = {"from": ball, "failed": failed, "pen": false}
	return _go(ctx, ball)


# Waits for the dark and sets the ball down.
func _go(ctx, ball: Vector3) -> bool:
	var fall = ctx.flow.get("fall")
	if fall != null and not ctx.flow.in_arena and not (fall.may_close() and fall.lost()):
		return false
	var to := _way_out(ctx, ball, _pen.from if _going.pen else Vector3.INF)
	if not to.is_finite():
		_going = {}
		return false
	_tell(ctx, ball, to, _going.failed)
	var player: Node = ctx.player
	player.call("bring_back", to, Vector3.ZERO)
	if fall != null:
		if ctx.flow.in_arena:
			fall.set_down()
		else:
			fall.went_back()
	_forget()
	_last = to
	return true


# One line in the log for every rescue: each one is a hole somewhere in a park. Ways are in degrees, 0 is north (-z).
func _tell(ctx, from: Vector3, to: Vector3, failed: Array[Dictionary]) -> void:
	var terrain = ctx.get("terrain")
	var park := "arena" if ctx.flow.in_arena else String(terrain.map().park.get("map", "none")) if terrain != null else "none"
	var ways := failed.map(func(one: Dictionary) -> int: return posmod(roundi(rad_to_deg(atan2(one.way.x, -one.way.z))), 360))
	print("wedge_rescue park=%s from=%.1v to=%.1v pushed_s=%.1f failed=%s" % [park, from, to, _pen.pushed_s if _going.pen else _pushed_s, ways])


func _forget() -> void:
	_pen.forget()
	_begin_again()


func _begin_again() -> void:
	_going = {}
	_tries.clear()
	_pushed_s = 0.0
	_look_s = 0.0


# How far the ball came since the last tick. A tick left out, as in a pause or a scene, ends what was tried before it.
func _follow(ctx, ball: Vector3) -> Vector3:
	var tick := Engine.get_physics_frames()
	var where := Vector2i(ctx.run.stage, int(ctx.flow.in_arena))
	var moved := ball - _last if _last.is_finite() else Vector3.ZERO
	if where != _where or moved.length() > JUMP_M:
		_places.clear()
		_forget()
		moved = Vector3.ZERO
	elif tick - _last_tick > 1:
		_forget()
	_where = where
	_last = ball
	_last_tick = tick
	return moved


# The level way the player pushes now, zero for none. A brake is held to stay, so it is no push.
func _push_way(delta: float, player) -> Vector3:
	var intent = player.intent
	_boost_s = maxf(0.0, _boost_s - delta)
	if intent.boost_pressed or intent.shift_pressed or intent.movement_pressed:
		_boost_s = BOOST_S
	if intent.brake_held:
		return Vector3.ZERO
	var held: Vector3 = player.held_heading()
	if intent.move.length_squared() >= 0.02:
		return held.normalized()
	if _boost_s <= 0.0:
		return Vector3.ZERO
	var ahead: Vector3 = -player.view_basis().z
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


func _try(way: Vector3, delta: float, gain: float) -> void:
	var nearest := {}
	var most := SAME_WAY
	for one in _tries:
		var same: float = way.dot(one.way)
		if same > most:
			most = same
			nearest = one
	if nearest.is_empty():
		nearest = {"way": way, "s": 0.0, "gain": 0.0, "failed": false}
		_tries.append(nearest)
	nearest.s += delta
	nearest.gain += gain
	if nearest.s >= TRIED_S:
		nearest.failed = nearest.gain < nearest.s * CREEP_MPS
		nearest.s = 0.0
		nearest.gain = 0.0


# Something has the ball, or the player has something else in hand.
func _held(ctx) -> bool:
	var player = ctx.player
	var kit = player.kit
	if player.frozen() or kit.hooked or kit.mounted or kit.plant_time > 0.0 or player.in_set_piece():
		return true
	if ctx.flow.ride_carrying() or ctx.flow.start_pick_open():
		return true
	var busy = ctx.get("screen_busy")
	if is_instance_valid(busy) and busy.riding():
		return true
	var fleet = ctx.spawner.get("fleet") if is_instance_valid(ctx.get("spawner")) else null
	if is_instance_valid(fleet) and fleet.holds.holding():
		return true
	var game = ctx.root
	var take = game.get("launch_take")
	return game.has_method("menu_held") and game.menu_held() or is_instance_valid(take) and take.busy()


func _wedged(ctx, ball: Vector3, failed: Array[Dictionary]) -> bool:
	var look := Look.new(ctx.player, LOOK_M)
	var touched := look.stops(ball, Vector3.UP * ROOF_M)
	var untried := false
	for i in WAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / WAYS)
		if look.stops(ball, way * WAY_M):
			touched = true
			if CLIMBS.all(func(climb: float) -> bool: return look.stops(ball, (way * cos(climb) + Vector3.UP * sin(climb)) * WAY_M)):
				continue
		if not failed.any(func(one: Dictionary) -> bool: return way.dot(one.way) >= TRIED_WAY):
			untried = true
	if not touched:
		return false
	if not untried:
		return true
	if _pushed(ctx, ball):
		return false
	return _all_round(failed) or failed.any(func(one: Dictionary) -> bool: return not look.stops(ball, one.way * WAY_M))


# Water and wind can hold a ball on open ground too.
func _pushed(ctx, ball: Vector3) -> bool:
	var world = ctx.root.get("world")
	return is_instance_valid(world) and world.pushes_at(ball)


func _all_round(failed: Array[Dictionary]) -> bool:
	return failed.size() >= ROUND and _widest_open(failed) <= ROUND_OPEN


# The widest angle between two neighbours of these ways.
func _widest_open(failed: Array[Dictionary]) -> float:
	var turns := failed.map(func(one: Dictionary) -> float: return atan2(one.way.x, -one.way.z))
	turns.sort()
	var widest: float = turns[0] + TAU - turns[-1]
	for i in range(1, turns.size()):
		widest = maxf(widest, turns[i] - turns[i - 1])
	return widest


func _jumps_out(player, ball: Vector3) -> bool:
	var look := Look.new(player, LOOK_M)
	var speed: float = player.tuning.f("jump_speed")
	var up := look.free_m(ball, Vector3.UP * speed * speed / (2.0 * player.tuning.f("gravity")))
	if up < JUMP_UP_M:
		return false
	return range(WAYS).any(func(i: int) -> bool:
		return not look.stops(ball + Vector3.UP * up, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / WAYS) * JUMP_OUT_M))


# Keeps the place the ball rolls over, four times a second. A place it comes by again is the last one again.
func _note(delta: float, ctx, ball: Vector3) -> void:
	_note_s -= delta
	if _note_s > 0.0:
		return
	_note_s = NOTE_EVERY_S
	var state = ctx.player.state
	var hurt: bool = ctx.run.hp < _hp
	_hp = ctx.run.hp
	if hurt or not state.on_floor() or state.contact_normal.y < FIRM_UP or state.planar_speed() < ROLLING_MPS or _held(ctx):
		return
	for i in _places.size():
		if _places[i].at.distance_to(ball) < APART_M:
			var known: Dictionary = _places.pop_at(i)
			if _sound(ctx, known):
				_places.append(known)
				return
			break
	var place := _survey(ctx, ball)
	if place.is_empty():
		return
	_places.append(place)
	if _places.size() > PLACES:
		_places.pop_front()


# The last free place far enough off, INF while it is not to be had: whatever lies on it now may pass. A place inside
# the pen that began at `pen` is none.
func _way_out(ctx, ball: Vector3, pen := Vector3.INF) -> Vector3:
	for i in range(_places.size() - 1, -1, -1):
		if _places[i].at.distance_to(ball) > AWAY_M and _places[i].at.distance_to(pen) > Pen.ROAM_M:
			return _places[i].at if _sound(ctx, _places[i]) else Vector3.INF
	return Vector3.INF


func _sound(ctx, place: Dictionary) -> bool:
	var now := _survey(ctx, place.at)
	return not now.is_empty() and absf(now.at.y - place.at.y) < SAME_M and (now.floor != place.floor or now.lay.is_equal_approx(place.lay))


# The seat of a ball at `at`, empty where it has no firm ground all round, no room, or would come to harm.
func _survey(ctx, at: Vector3) -> Dictionary:
	var look := Look.new(ctx.player)
	var place := {}
	for side: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var hit := look.floor_under(at + side * look.radius)
		if hit.is_empty() or hit.normal.y < FIRM_UP:
			return {}
		if place.is_empty():
			place = {"at": Vector3(at.x, hit.position.y + look.radius / hit.normal.y + SEAT_M, at.z),
				"floor": hit.collider_id, "lay": hit.collider.global_transform}
	if not look.fits(place.at) or not Look.new(ctx.player, ROOM_M).fits(place.at + Vector3.UP * (ROOM_M + 0.1)):
		return {}
	var world = ctx.root.get("world")
	if is_instance_valid(world) and (world.carries_at(place.at) or world.harms_at(place.at)):
		return {}
	return place


# Pushes that leave the ball in one small area: a gap it creeps along and cannot climb out of. On free ground a key held for
# a tenth of a second makes it faster than SLOW_MPS, so three ways held in turn, wide apart, each up against something
# solid, are no rest, no brake, no circle and no wall with a way beside it.
class Pen:
	const ROAM_M := 6.0
	const PENNED_S := 6.0
	const SLOW_MPS := 4.0
	# A boost along the gap may be faster for a moment.
	const FAST_MOST_S := 0.5
	# A way has failed when it was held this straight for TRIED_S and gained less than this. Rolling again over ground the
	# ball already had that way is no gain, so a way that failed stays so until the ball gets further along it.
	const STRAIGHT := 0.9
	const GAIN_MPS := 0.5
	# Whatever moves this near may take the ball along or let it go: a machine, a gate, a lift.
	const MOVING_M := 3.0
	# But no longer than this: then it holds the ball like everything else.
	const MOVING_MOST_S := 15.0

	var from := Vector3.INF
	var pushed_s := 0.0
	var _fast_s := 0.0
	# A way failed since the last look.
	var _news := false
	var _ways: Array[Dictionary] = []
	var _way := Vector3.ZERO
	var _s := 0.0
	var _gain := 0.0

	func forget() -> void:
		from = Vector3.INF
		pushed_s = 0.0
		_fast_s = 0.0
		_news = false
		_ways.clear()
		_way = Vector3.ZERO

	func left(ball: Vector3) -> bool:
		return ball.distance_to(from) >= ROAM_M

	func waited() -> bool:
		return pushed_s >= MOVING_MOST_S

	func failed() -> Array[Dictionary]:
		return _ways.filter(func(one: Dictionary) -> bool: return one.failed and (one.solid or waited()))

	func step(delta: float, player, ball: Vector3, way: Vector3, moved: Vector3) -> void:
		if player.state.planar_speed() >= SLOW_MPS:
			_fast_s += delta
		if left(ball) or _fast_s > FAST_MOST_S:
			forget()
			from = ball
		pushed_s += delta
		if way.dot(_way) < STRAIGHT:
			_way = way
			_s = 0.0
			_gain = 0.0
		_s += delta
		_gain += moved.dot(way)
		if _s >= TRIED_S:
			var look := Look.new(player, LOOK_M)
			_note(way, ball, _s * GAIN_MPS, look.stops(ball, way * WAY_M), look.ends_at_solid(ball, way * WAY_M))
			_s = 0.0
			_gain = 0.0

	func _note(way: Vector3, ball: Vector3, enough: float, stopped: bool, solid: bool) -> void:
		var gone_wrong := stopped and _gain < enough
		for one in _ways:
			if way.dot(one.way) > SAME_WAY:
				var further: float = ball.dot(one.way) - one.reach
				one.reach = maxf(one.reach, ball.dot(one.way))
				gone_wrong = gone_wrong or (further < enough and (stopped or one.failed))
				one.failed = gone_wrong
				if stopped:
					one.solid = solid
				_news = _news or gone_wrong
				return
		_news = _news or gone_wrong
		_ways.append({"way": way, "failed": gone_wrong, "solid": solid, "reach": ball.dot(way)})

	# Time to look whether it is one.
	func due() -> bool:
		if pushed_s < PENNED_S or not _news:
			return false
		_news = false
		return true


# What stands round the ball, for whatever can stop it. `more` makes the one that looks larger than the real one.
class Look:
	var radius: float
	var _space: PhysicsDirectSpaceState3D
	var _query := PhysicsShapeQueryParameters3D.new()

	func _init(player, more := 0.0) -> void:
		var body: RigidBody3D = player.body()
		radius = body.shape_owner_get_shape(0, 0).radius + more
		var ball := SphereShape3D.new()
		ball.radius = radius
		_query.shape = ball
		_query.collision_mask = body.collision_mask
		_query.exclude = [body.get_rid()]
		_space = body.get_world_3d().direct_space_state

	func stops(from: Vector3, motion: Vector3) -> bool:
		_query.transform = Transform3D(Basis.IDENTITY, from)
		_query.motion = motion
		return _space.cast_motion(_query)[0] < 1.0

	func free_m(from: Vector3, motion: Vector3) -> float:
		_query.transform = Transform3D(Basis.IDENTITY, from)
		_query.motion = motion
		return _space.cast_motion(_query)[0] * motion.length()

	# Something is in the way, and all of it stays where it is.
	func ends_at_solid(from: Vector3, motion: Vector3) -> bool:
		_query.transform = Transform3D(Basis.IDENTITY, from)
		_query.motion = motion
		var free := _space.cast_motion(_query)
		return free[0] < 1.0 and not moving_at(from + motion * free[1])

	func moving_at(at: Vector3) -> bool:
		_query.transform = Transform3D(Basis.IDENTITY, at)
		_query.motion = Vector3.ZERO
		return _space.intersect_shape(_query).any(func(hit: Dictionary) -> bool: return _moves(hit.collider))

	# A gate or a lift, not a machine.
	func carried_at(at: Vector3) -> bool:
		_query.transform = Transform3D(Basis.IDENTITY, at)
		_query.motion = Vector3.ZERO
		return _space.intersect_shape(_query).any(func(hit: Dictionary) -> bool: return hit.collider is AnimatableBody3D)

	func fits(at: Vector3) -> bool:
		_query.transform = Transform3D(Basis.IDENTITY, at)
		_query.motion = Vector3.ZERO
		return _space.intersect_shape(_query, 1).is_empty()

	# Ground that stays where it is, or nothing.
	func floor_under(at: Vector3) -> Dictionary:
		var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * (radius + FIRM_M), _query.collision_mask, _query.exclude)
		var hit := _space.intersect_ray(ray)
		return {} if hit.is_empty() or _moves(hit.collider) else hit

	static func _moves(body: Object) -> bool:
		return not body is StaticBody3D or body is AnimatableBody3D or body.is_in_group("enemy")
