extends RefCounted

# While a Warden or boss is awake, each small machine waiting its turn has a place of its own on a
# ring round the ball, so that they do not stand in a heap. A place is a bearing and a distance from
# the ball: it travels with the ball and is kept for as long as its holder asks for it. Each walks
# to and fro about its place, a moment after the one before, and never past a neighbour. A place is
# only given where its holder can walk to it: no wall, ledge or drop, and dry while a dry one is to
# be had. In a flood they wade.

const LandingBook := preload("res://src/combat/landing_book.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Roster := preload("res://src/combat/roster.gd")
const FreeGround := preload("res://src/combat/free_ground.gd")

# The least distance between two walking machines, and from a heavy one to any other.
const APART_M := 5.0
# The ring most of them wait on.
const NEAREST_M := PackPressure.WAIT_M + 0.5
const HEAVY_APART_M := 7.0
# A second ring this much further out takes whoever finds the first one full, or this much further
# in where that would be past holding distance. Two ordinary machines on rings a step apart are clear
# of each other at any bearing, the step being no less than APART_M.
const RING_STEP_M := 5.0
const BEARINGS := 36
# How far each walks to either side, how long one to and fro takes, and the most one lags another.
const SWAY_M := 1.2
const SWAY_S := 9.0
const SHIFT_S := 1.2
# On the way, to its place or off the ring, a machine leans off any other that is closer than this.
const SHY_M := 4.0
# Two walkers on one ring, out of step, come this much closer than their places are.
const SWAY_SLACK_M := 1.0
# A place not asked for this long is free again.
const LAPSE_S := 1.0
# How often a kept place is looked at again, and how long one refused waits to ask again.
const RECHECK_S := 0.5
# A place lies on the ball's level, give or take this, or it is no place.
const LEVEL_M := 6.0
# The way to a place is felt out this often. A rise or drop of more than STEP_M in one stride is a
# ledge or an edge, and anything a body this high up runs into is a wall.
const STRIDE_M := 1.5
const STEP_M := 1.2
const SHIN_M := 0.5
# The way from the holder is felt out this far; further off it is looked at again on the way.
const AHEAD_M := 15.0
# A ball with no floor this near under it is in the air, and places are left as they are.
const AIR_M := 4.0
const WORLD_LAYER := 1
# Whoever has left ground that is kept free stays this far off its edge, and no new place is given nearer.
# A place already held may come up to the edge, so a small turn of the ground moves nobody.
const CLEAR_M := 1.5
# Nobody on the way out walks closer to the ball than this.
const BALL_ROOM_M := 3.5

static var _held := {}
static var _refused := {}
static var _out := {}
# The step in which the places not asked for were last given back.
static var _lapsed_in := -1
static var _free := {}
static var _leaving := {}
static var _moves_up := false


static func _reset() -> void:
	_free = {}
	_leaving = {}
	_moves_up = false
	_held = {}
	_refused = {}
	_out = {}
	_lapsed_in = -1


static func forget() -> void:
	_reset()


# Whether one that waits on the outer ring takes a place further in as soon as one is free. Its blow may not
# reach the ball from out there, so in a fight with few turns it would never get one.
static func let_move_up(on: bool) -> void:
	_moves_up = on


# Ground that nobody waits on, in a fight or out of one, until the same `name` is given an empty shape. Give
# it again whenever it moves. The shape is a strip or a sector (combat/free_ground.gd):
#   {"points": [Vector3, ...], "half": 5.0}
#   {"centre": Vector3, "toward": Vector3, "angle_deg": 90.0, "reach": 60.0}
static func keep_free(name: String, shape: Dictionary) -> void:
	if shape.is_empty():
		_free.erase(name)
		if _free.is_empty():
			_leaving.clear()
	else:
		_free[name] = shape


# The way a walker that means to go `desired` goes: off kept ground at its pace, by the shorter side it can
# walk, and never back onto it.
static func step_aside(unit: Node3D, desired: Vector3, pace: float) -> Vector3:
	if _free.is_empty() or pace <= 0.0:
		return desired
	var id := unit.get_instance_id()
	var at := unit.global_position
	for name: String in _free:
		var shape: Dictionary = _free[name]
		var off := FreeGround.outside(shape, at)
		var mine: Dictionary = _leaving.get(id, {})
		var leaves: bool = mine.get("name", "") == name
		if off >= CLEAR_M:
			if leaves:
				_leaving.erase(id)
			continue
		var ways := FreeGround.ways_out(shape, at)
		if off >= 0.0 and not leaves:
			desired -= ways[0].way * minf(0.0, desired.dot(ways[0].way))
			continue
		var frame := Engine.get_physics_frames()
		if not leaves or (mine.number == null and frame >= int(mine.look)):
			mine = {"name": name, "number": _walkable_way(unit, ways), "look": frame + ceili(RECHECK_S * Engine.physics_ticks_per_second)}
			_leaving[id] = mine
		for way: Dictionary in ways:
			if way.number == mine.number:
				return _past_ball(unit, way.way) * pace
		return Vector3.ZERO
	return desired


# The shortest way out that has floor, no wall, no other kept ground and not the ball's way out at its end.
# Null when there is none.
static func _walkable_way(unit: Node3D, ways: Array[Dictionary]) -> Variant:
	var at := unit.global_position
	var feet := _floor(unit, Vector3(at.x, at.y - float(unit.half_height), at.z), STEP_M)
	for way: Dictionary in ways:
		var end: Vector3 = at + way.way * (float(way.metres) + CLEAR_M)
		if LandingBook.in_exit(end) or _free.values().any(func(shape: Dictionary) -> bool: return FreeGround.outside(shape, end) < 0.0):
			continue
		if feet == INF or _walk(unit, Vector3(at.x, feet, at.z), end, INF) != INF:
			return way.number
	return null


static func _past_ball(unit: Node3D, way: Vector3) -> Vector3:
	var target = unit.get("target")
	if target == null or not target.has_method("ball_position"):
		return way
	var off: Vector3 = unit.global_position - target.ball_position()
	off.y = 0.0
	var gap := off.length()
	if gap >= BALL_ROOM_M or gap < 0.05:
		return way
	return way - off / gap * minf(0.0, way.dot(off / gap))


# Whether a place and the straight way to it stay off kept ground, by `room` metres at the place.
static func _off_free_ground(unit: Node3D, ball: Vector3, yaw: float, far: float, room: float) -> bool:
	for shape: Dictionary in _free.values():
		for off: float in [-SWAY_M, 0.0, SWAY_M]:
			if FreeGround.outside(shape, _point(ball, yaw + off / far, far)) < room:
				return false
		if FreeGround.outside(shape, unit.global_position) >= 0.0 and FreeGround.crossed(shape, unit.global_position, _point(ball, yaw, far)):
			return false
	return true


# The way a unit walks to its place at its pace, or INF when there is no place to be had.
static func toward(unit: Node3D, ball: Vector3, near: float, pace: float) -> Vector3:
	var spot := place(unit, ball, near)
	if spot == Vector3.INF:
		return Vector3.INF
	var way := Vector3(spot.x - unit.global_position.x, 0.0, spot.z - unit.global_position.z)
	return (way.limit_length(1.0) + _lean(unit)).limit_length(1.0) * pace


# The way of one that has left the ring for the ball, leaning off whoever is close, so that two that
# make for one spot do not run as one. Outside a big fight it is `way`.
static func spread(unit: Node3D, way: Vector3, pace: float) -> Vector3:
	if LandingBook.fight_cap() <= 0:
		return way
	var id := unit.get_instance_id()
	_lapse(Engine.get_physics_frames())
	_held.erase(id)
	_out[id] = {"unit": unit, "frame": Engine.get_physics_frames()}
	return (way / pace + _lean(unit)).limit_length(1.0) * pace


# Away from whoever walks too close, harder the closer. Two on one spot part to either side, by their order in the tree.
static func _lean(unit: Node3D) -> Vector3:
	var id := unit.get_instance_id()
	var at := unit.global_position
	var lean := Vector3.ZERO
	for walkers: Dictionary in [_held, _out]:
		for other: int in walkers:
			if other == id:
				continue
			var walker = walkers[other].unit
			if not is_instance_valid(walker):
				continue
			var off: Vector3 = at - walker.global_position
			# Most stand too far off along one axis alone, and need no root.
			if absf(off.x) >= SHY_M or absf(off.z) >= SHY_M:
				continue
			off.y = 0.0
			var gap := off.length()
			if gap >= SHY_M:
				continue
			var away := off / gap if gap > 0.05 else Vector3(1.0 if unit.is_greater_than(walker) else -1.0, 0.0, 0.0)
			lean += away * (SHY_M - gap) / SHY_M * 3.0
	return lean


# Where a unit waits, `near` metres or one ring further from the ball. INF when there is nowhere.
# A unit has a `kind`, a `half_height` and a `terrain`, which may be null, and stands in a world.
static func place(unit: Node3D, ball: Vector3, near: float) -> Vector3:
	var id := unit.get_instance_id()
	var frame := Engine.get_physics_frames()
	var every := ceili(RECHECK_S * Engine.physics_ticks_per_second)
	_lapse(frame)
	_out.erase(id)
	var mine: Dictionary = _held.get(id, {})
	if not mine.is_empty():
		var good := _clear_of_exit(ball, mine.yaw, mine.far) and _off_free_ground(unit, ball, mine.yaw, mine.far, 0.0)
		if good and frame >= int(mine.look):
			mine.look = frame + every
			var under := _under(unit, ball)
			good = under == INF or _reachable(unit, ball, under, _point(ball, mine.yaw, mine.far), mine.wade)
			if good and _moves_up and float(mine.far) > near and under != INF:
				_held.erase(id)
				if not _take_place(unit, ball, [near], under):
					_held[id] = mine
				mine = _held[id]
		if good:
			mine.frame = frame
			return _point(ball, mine.yaw + _sway(unit, mine.far, frame), mine.far)
		_held.erase(id)
	if frame < int(_refused.get(id, 0)):
		return Vector3.INF
	var floor_y := _under(unit, ball)
	if floor_y == INF:
		return Vector3.INF
	var out := near + RING_STEP_M
	var second := out if out <= PackPressure.HOLD_M else minf(near, PackPressure.WAIT_M + 0.5)
	if _take_place(unit, ball, [near, second], floor_y):
		return _point(ball, _held[id].yaw + _sway(unit, _held[id].far, frame), _held[id].far)
	_refused[id] = frame + every
	return Vector3.INF


# Gives a unit the first free place on these rings, a dry one if there is any. False when there is none.
static func _take_place(unit: Node3D, ball: Vector3, rings: Array, floor_y: float) -> bool:
	var heavy := String(Roster.row(String(unit.kind)).get("chassis", "")) == "heavy"
	var apart := HEAVY_APART_M if heavy else APART_M
	var own := atan2(unit.global_position.x - ball.x, unit.global_position.z - ball.z)
	var feet := _feet(unit)
	# The first place in water, for when nothing dry is left.
	var wet := {}
	for far: float in rings:
		# The free bearing nearest to where it stands, so nobody crosses the ring for a place.
		for step in range(0, BEARINGS + 1):
			var yaw := own + ceilf(step * 0.5) * (1.0 if step % 2 else -1.0) * TAU / BEARINGS
			if not _clear_of_others(ball, yaw, far, apart) or not _clear_of_exit(ball, yaw, far) \
					or not _off_free_ground(unit, ball, yaw, far, CLEAR_M):
				continue
			var spot := _point(ball, yaw, far)
			# Its own way first: one that is shut in finds that out at its first stride.
			var walked := _from_unit(unit, feet, spot)
			if walked == INF and feet != INF:
				continue
			var there := _from_ball(unit, ball, floor_y, spot)
			if there == INF or not _meets(unit, walked, spot, there):
				continue
			if not _is_wet(unit, spot, there):
				_take(unit, ball, yaw, far, apart, false)
				return true
			if wet.is_empty():
				wet = {"yaw": yaw, "far": far}
	if not wet.is_empty():
		_take(unit, ball, wet.yaw, wet.far, apart, true)
		return true
	return false


static func _take(unit: Node3D, ball: Vector3, yaw: float, far: float, apart: float, wade: bool) -> Vector3:
	var frame := Engine.get_physics_frames()
	_held[unit.get_instance_id()] = {"unit": unit, "yaw": yaw, "far": far, "apart": apart, "wade": wade,
		"frame": frame, "look": frame + ceili(RECHECK_S * Engine.physics_ticks_per_second)}
	return _point(ball, yaw + _sway(unit, far, frame), far)


static func _point(ball: Vector3, yaw: float, far: float) -> Vector3:
	return ball + Vector3(sin(yaw), 0.0, cos(yaw)) * far


# The turn off its place a unit is at now. Its number in the pack sets how far behind it walks.
static func _sway(unit: Node3D, far: float, frame: int) -> float:
	var number: int = unit.lod_slot_id() if unit.has_method("lod_slot_id") else unit.get_index()
	var late := SHIFT_S * fposmod(number * 0.618034, 1.0)
	return SWAY_M / far * sin(TAU * (float(frame) / Engine.physics_ticks_per_second - late) / SWAY_S)


# Out of the way out through the whole walk.
static func _clear_of_exit(ball: Vector3, yaw: float, far: float) -> bool:
	for off: float in [-SWAY_M, 0.0, SWAY_M]:
		if LandingBook.in_exit(_point(ball, yaw + off / far, far)):
			return false
	return true


static func _clear_of_others(ball: Vector3, yaw: float, far: float, apart: float) -> bool:
	var spot := _point(ball, yaw, far)
	for other: Dictionary in _held.values():
		var need := maxf(apart, other.apart)
		# Rings that far apart keep them clear however they walk.
		if absf(far - float(other.far)) >= need:
			continue
		if spot.distance_to(_point(ball, other.yaw, other.far)) < need + SWAY_SLACK_M:
			return false
	return true


# The floor under the ball, or INF while it flies.
static func _under(unit: Node3D, ball: Vector3) -> float:
	return _floor(unit, Vector3(ball.x, ball.y - AIR_M * 0.5, ball.z), AIR_M * 0.5)


# Floor at the ball's level, dry unless it may `wade`, with a clear walk to it from the ball and from
# the unit.
static func _reachable(unit: Node3D, ball: Vector3, floor_y: float, spot: Vector3, wade: bool) -> bool:
	var there := _from_ball(unit, ball, floor_y, spot)
	if there == INF or (not wade and _is_wet(unit, spot, there)):
		return false
	var feet := _feet(unit)
	var walked := _from_unit(unit, feet, spot)
	return feet == INF or (walked != INF and _meets(unit, walked, spot, there))


# The floor at the spot when the ball could roll there on its own level, or INF.
static func _from_ball(unit: Node3D, ball: Vector3, floor_y: float, spot: Vector3) -> float:
	var there := _walk(unit, Vector3(ball.x, floor_y, ball.z), spot, INF)
	return INF if there == INF or absf(there - floor_y) > LEVEL_M else there


static func _is_wet(unit: Node3D, spot: Vector3, there: float) -> bool:
	var ground: Variant = unit.terrain
	return ground != null and ground.has_method("on_water") and ground.on_water(Vector3(spot.x, there + 0.05, spot.z))


# The floor the unit stands on, or INF.
static func _feet(unit: Node3D) -> float:
	var at := unit.global_position
	return _floor(unit, Vector3(at.x, at.y - float(unit.half_height), at.z), STEP_M)


# The floor where the unit's own walk to the spot ends, or INF. One in the air has not begun to walk.
static func _from_unit(unit: Node3D, feet: float, spot: Vector3) -> float:
	return INF if feet == INF else _walk(unit, Vector3(unit.global_position.x, feet, unit.global_position.z), spot, AHEAD_M)


# Whether the unit's walk and the ball's end on the same floor. A walk cut short, or none, says nothing against it.
static func _meets(unit: Node3D, walked: float, spot: Vector3, there: float) -> bool:
	var at := unit.global_position
	return walked == INF or Vector2(spot.x - at.x, spot.z - at.z).length() > AHEAD_M or absf(walked - there) <= STEP_M


# Walks the floor from a point on it towards `to`, `limit` metres at most. The floor's height where
# the walk ends, or INF when it meets a wall, a ledge or a drop.
static func _walk(unit: Node3D, from: Vector3, to: Vector3, limit: float) -> float:
	var way := Vector2(to.x - from.x, to.z - from.z).limit_length(limit)
	var strides := maxi(1, ceili(way.length() / STRIDE_M))
	var at := from
	# A search walks many hundred strides at once, so one question to the park serves them all.
	var query := _question(unit)
	var space := unit.get_world_3d().direct_space_state
	var up := Vector3.UP * (STEP_M + 0.1)
	var shin := Vector3.UP * SHIN_M
	for i in range(1, strides + 1):
		var next := Vector3(from.x + way.x * i / strides, at.y, from.z + way.y * i / strides)
		query.from = next + up
		query.to = next - up
		var floor_hit := space.intersect_ray(query)
		if floor_hit.is_empty():
			return INF
		next.y = floor_hit.position.y
		query.from = at + shin
		query.to = next + shin
		if not space.intersect_ray(query).is_empty():
			return INF
		at = next
	return at.y


# The floor within `reach` above or below a point, or INF.
static func _floor(unit: Node3D, point: Vector3, reach: float) -> float:
	var query := _question(unit)
	query.from = point + Vector3.UP * (reach + 0.1)
	query.to = point + Vector3.DOWN * (reach + 0.1)
	var hit := unit.get_world_3d().direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else float(hit.position.y)


# A look at the solid park, past the ball.
static func _question(unit: Node3D) -> PhysicsRayQueryParameters3D:
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WORLD_LAYER)
	var target = unit.get("target")
	if target is CollisionObject3D:
		query.exclude = [target.get_rid()]
	return query


# The whole crowd asks in one step, and one look a step is enough for all of them.
# One deleted outright in the middle of a step keeps its place until the next; nothing in the game does that today.
static func _lapse(frame: int) -> void:
	if frame == _lapsed_in:
		return
	_lapsed_in = frame
	var limit := ceili(LAPSE_S * Engine.physics_ticks_per_second)
	for id in _held.keys():
		var entry: Dictionary = _held[id]
		if not is_instance_valid(entry.unit) or frame - int(entry.frame) > limit:
			_held.erase(id)
	for id in _leaving.keys():
		if not is_instance_id_valid(id):
			_leaving.erase(id)
	for id in _out.keys():
		var entry: Dictionary = _out[id]
		if not is_instance_valid(entry.unit) or frame - int(entry.frame) > limit:
			_out.erase(id)
