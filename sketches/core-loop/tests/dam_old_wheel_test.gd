# smoke: fixed-fps=15
extends SceneTree

# The old wheel beside the powerhouse wall in the Dam. Its box once touched the wall with one
# corner and left a notch on each side, where a ball lost its speed or came to rest. The real
# player ball rides at the spot from every side, with the wheel as it stood and as it stands now.
# As it stood must be red. Stops and losses are read as tools/qa/stuck_search.gd reads them.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const WHEEL := "old_runner"
const AS_IT_STOOD := {"at": [90.0, 0, 493.0], "yaw_deg": 150, "solid": [13.0, 12.5, 13.0]}
# Put in at run time, so the rides are the same before and after the Dam is baked with it.
const AGAINST_THE_WALL := {"at": [92.5, 0, 489.75], "yaw_deg": 270, "solid": [11.9, 12.5, 13.0]}

# Where a ball's middle is when it is in the old notches, the new corner, against the new north face and at the wheel.
const AIMS := [Vector2(97.7, 489.5), Vector2(97.7, 492.5), Vector2(97.7, 496.7), Vector2(97.7, 482.8), Vector2(92.5, 489.75)]
const BEARINGS_DEG := [-90.0, -70.0, -45.0, -20.0, 0.0, 20.0, 45.0, 70.0, 90.0]
const RUNS_M := [9.0, 16.0]
# The start the search names for this place, and the ground round it.
const FOUND_FROM := Vector2(84.5, 479.5)
const FOUND_DEG := [30.0, 45.0, 60.0]
const SPEEDS := [14.0, 30.0]
const SPOT := Vector2(96.0, 491.0)

const RIDE_S := 8.0
const GONE_M := 30.0
const SLOW_MPS := 1.0
const SLOW_S := 3.0
const PEN_S := 6.0
const ESCAPE_M := 5.0
const ESCAPE_S := 3.0
const LOSS_S := 0.1
const LOSS := 0.5
const LOSS_FROM_MPS := 7.0
const LANDING_MPS := 5.0
const STEEP_Y := 0.707
# So straight on, any flat wall takes half the speed: measured on the box's own flat side, at 0.81 half of it is left.
const SQUARE_DOT := 0.8
const NOTCH_DOT := -0.26
# The keys of the keyboard, as turns of 45 degrees away from the way the ball was going.
const KEYS := {4: "back", 2: "side", 6: "other side", 3: "back and side", 5: "back and other side", 1: "on and side", 7: "on and other side"}
const WORLD := 1

var _t := T.new("dam_old_wheel_test")
var _game
var _source := Intent.Scripted.new()
var _hz := 90


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	await _boot()
	var row := _wheel_row()
	var written := row.duplicate(true)
	_t.check("the park's file holds one of the two places", _same(written, AGAINST_THE_WALL) or _same(written, AS_IT_STOOD), JSON.stringify(written))
	# The same rides for both: only starts that are free both times.
	var rides := _rides()
	for place: Dictionary in [AS_IT_STOOD, AGAINST_THE_WALL]:
		await _put(row, place)
		rides = rides.filter(func(ride: Dictionary) -> bool: return _free(ride.from))
	await _put(row, AS_IT_STOOD)
	var before := await _all(rides, "as it stood")
	await _put(row, AGAINST_THE_WALL)
	var after := await _all(rides, "against the wall")
	_t.check("as it stood: at least 130 rides touch the wheel or the wall", before.met >= 130, str(before.met))
	_t.check("against the wall: at least 130 rides touch the wheel or the wall", after.met >= 130, str(after.met))
	_t.check("planted fault, as it stood: balls come to rest in a notch", int(before.stops.get("notch", 0)) > 0, JSON.stringify(before.stops))
	_t.check("planted fault, as it stood: balls lose half their speed on a slant", int(before.losses.get("slanted", 0)) > 0, JSON.stringify(before.losses))
	_t.eq("against the wall: no ball comes to rest but plainly against a face", _not_plain(after.stops), {})
	_t.eq("against the wall: no ball is wedged", after.trapped, 0)
	_t.eq("against the wall: speed is halved only by a square hit", after.losses.get("slanted", 0), 0)
	quit(_t.verdict())


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.ground_behind_menu = false
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.run.run_seed_override = 1
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var terrain = _game.ctx.terrain
	for i in 3000:
		if terrain.rows_ready(1) and terrain.is_ready(1) and _game.flow.state_name() == "stage":
			break
		await process_frame
	for i in 60:
		await physics_frame
	_hz = Engine.physics_ticks_per_second


func _wheel_row() -> Dictionary:
	for row: Dictionary in _game.ctx.terrain.map().park.pipe_rows:
		if row.id == WHEEL:
			return row
	return {}


static func _same(row: Dictionary, place: Dictionary) -> bool:
	return Vector3(row.at[0], row.at[1], row.at[2]).is_equal_approx(Vector3(place.at[0], place.at[1], place.at[2])) \
		and is_equal_approx(float(row.yaw_deg), float(place.yaw_deg)) \
		and Vector3(row.solid[0], row.solid[1], row.solid[2]).is_equal_approx(Vector3(place.solid[0], place.solid[1], place.solid[2]))


func _put(row: Dictionary, place: Dictionary) -> void:
	row.merge(place.duplicate(true), true)
	_game.world.rebuild_pipe_works()
	for i in 10:
		await physics_frame


func _rides() -> Array:
	var out := []
	for aim: Vector2 in AIMS:
		for degrees: float in BEARINGS_DEG:
			var way := Vector2.from_angle(deg_to_rad(degrees))
			for run: float in RUNS_M:
				var from := aim - way * run
				for speed: float in SPEEDS:
					out.append({"from": from, "way": Vector3(way.x, 0.0, way.y), "speed": speed})
	for x: float in [-2.0, 0.0, 2.0]:
		for z: float in [-2.0, 0.0, 2.0]:
			for degrees: float in FOUND_DEG:
				var way := Vector2.from_angle(deg_to_rad(degrees))
				for speed: float in SPEEDS:
					out.append({"from": FOUND_FROM + Vector2(x, z), "way": Vector3(way.x, 0.0, way.y), "speed": speed})
	return out


# Flat floor under it and nothing solid where the ball would sit.
func _free(from: Vector2) -> bool:
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(Vector3(from.x, 3.0, from.y), Vector3(from.x, -1.0, from.y), WORLD)
	down.exclude = [_game.player.body().get_rid()]
	var floor_hit := space.intersect_ray(down)
	if floor_hit.is_empty() or absf(floor_hit.position.y) > 0.2:
		return false
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS - 0.02
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = WORLD
	query.exclude = down.exclude
	query.transform = Transform3D(Basis.IDENTITY, Vector3(from.x, Tuning.RADIUS + 0.05, from.y))
	return space.intersect_shape(query, 1).is_empty()


func _hold(way: Vector3) -> void:
	_game.camera.yaw = atan2(-way.x, -way.z)
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_game.player.grant_immunity(1.0)


func _all(rides: Array, label: String) -> Dictionary:
	var out := {"met": 0, "stops": {}, "losses": {}, "trapped": 0}
	for ride: Dictionary in rides:
		var told := await _ride(ride)
		out.met += 1 if told.met else 0
		var tag := "%s: from (%.1f, %.1f) toward (%.2f, %.2f) at %.0f m/s" % [label, ride.from.x, ride.from.y, ride.way.x, ride.way.z, ride.speed]
		for loss: Dictionary in told.losses:
			out.losses[loss.kind] = int(out.losses.get(loss.kind, 0)) + 1
			if loss.kind != "square":
				print("loss %s %s, %.1f to %.1f m/s at (%.1f, %.1f) on %s" % [loss.kind, tag, loss.was, loss.now, loss.at.x, loss.at.z, loss.on])
		if told.stop == "":
			continue
		out.stops[told.stop] = int(out.stops.get(told.stop, 0)) + 1
		print("stop %s %s at (%.1f, %.1f, %.1f) after %.1f s on %s" % [told.stop, tag, told.at.x, told.at.y, told.at.z, told.t, told.on])
		if told.stop.begins_with("plain"):
			continue
		var ways := await _ways_out(told.at, ride.way)
		out.trapped += 1 if ways.is_empty() else 0
		print("  out by: %s" % (", ".join(ways) if not ways.is_empty() else "no key"))
	print("%s: %d rides, %d touched wheel or wall, stops %s, losses %s, wedged %d" % [label, rides.size(), out.met, out.stops, out.losses, out.trapped])
	return out


func _ride(ride: Dictionary) -> Dictionary:
	var player = _game.player
	var start := Vector3(ride.from.x, Tuning.RADIUS + 0.05, ride.from.y)
	player.reset_to(start, ride.way * float(ride.speed))
	_hold(ride.way)
	var out := {"met": false, "losses": [], "stop": "", "at": Vector3.ZERO, "on": "", "t": 0.0}
	var size := maxi(1, roundi(LOSS_S * _hz))
	var moves: Array[Vector3] = []
	var floors: Array[bool] = []
	moves.resize(size)
	moves.fill(Vector3.ZERO)
	floors.resize(size)
	floors.fill(false)
	var bumps := []
	var slow := 0
	var pen := 0
	var pen_at := start
	var quiet := 0
	for tick in range(1, roundi(RIDE_S * _hz) + 1):
		await physics_frame
		_hold(ride.way)
		if tick <= 3:
			continue
		var at: Vector3 = player.body().global_position
		var v: Vector3 = player.body().linear_velocity
		var contacts := _contacts()
		out.met = out.met or contacts.any(func(c: Dictionary) -> bool: return c.who != "")
		var slot := tick % size
		var was := moves[slot]
		var was_down := floors[slot]
		var last := moves[(slot + size - 1) % size]
		var speed := Vector2(v.x, v.z).length()
		var before := Vector2(was.x, was.z).length()
		if Vector2(last.x, last.z).length() - speed > 1.0:
			for contact: Dictionary in contacts:
				bumps.append(contact.merged({"tick": tick, "move": last}))
		moves[slot] = v
		floors[slot] = player.state.grounded
		quiet = maxi(0, quiet - 1)
		if before >= LOSS_FROM_MPS and speed <= before * (1.0 - LOSS) and was_down and quiet == 0 and tick > size + 3:
			quiet = _hz
			var seen := bumps.filter(func(c: Dictionary) -> bool: return tick - int(c.tick) <= size)
			bumps.clear()
			var kind := _hit_kind(seen)
			if kind != "":
				out.losses.append({"kind": kind, "was": before, "now": speed, "at": at, "on": _names(seen)})
		slow = slow + 1 if v.length() < SLOW_MPS else 0
		if at.distance_to(pen_at) > ESCAPE_M:
			pen_at = at
			pen = 0
		pen += 1
		if slow >= SLOW_S * _hz or pen >= PEN_S * _hz:
			out.stop = _held_kind(contacts, ride.way)
			out.at = at
			out.on = _names(contacts)
			out.t = float(tick) / _hz
			break
		if Vector2(at.x, at.z).distance_to(SPOT) > GONE_M:
			break
	_source.hold = {}
	return out


func _contacts() -> Array:
	var out := []
	var body := PhysicsServer3D.body_get_direct_state(_game.player.body().get_rid())
	for i in (body.get_contact_count() if body != null else 0):
		var other := body.get_contact_collider_object(i) as Node
		var path := String(other.get_path()) if other != null else ""
		var who := WHEEL if path.contains("/%s/" % WHEEL) else ("wall" if path.contains("/wall_") else "")
		out.append({"n": body.get_contact_local_normal(i), "who": who})
	return out


static func _names(contacts: Array) -> String:
	var seen := {}
	for contact: Dictionary in contacts:
		seen[contact.who if contact.who != "" else "other"] = true
	return "+".join(seen.keys())


# The flat directions of the faces that stand against a ball going `way`.
static func _against(contacts: Array, way: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for contact: Dictionary in contacts:
		var n: Vector3 = contact.n
		var flat := Vector3(n.x, 0.0, n.z)
		if n.y <= STEEP_Y and flat.length() >= 0.1 and -flat.normalized().dot(way) >= 0.2:
			out.append(flat.normalized())
	return out


# "square": one face met head on, or a right-angled corner met along its middle. "slanted": anything else
# that halves the speed. "": a landing, or nothing of the wheel or the wall.
static func _hit_kind(seen: Array) -> String:
	if not seen.any(func(c: Dictionary) -> bool: return c.who != ""):
		return ""
	for contact: Dictionary in seen:
		if contact.n.y > 0.5 and contact.move.y < -LANDING_MPS:
			return ""
	var way := Vector3(seen[0].move.x, 0.0, seen[0].move.z).normalized()
	var faces := _against(seen, way)
	for face in faces:
		if -face.dot(way) >= SQUARE_DOT:
			return "square"
	for a in faces:
		for b in faces:
			if absf(a.dot(b)) < 0.3 and -(a + b).normalized().dot(way) >= SQUARE_DOT:
				return "square"
	return "slanted"


# As the search names what holds a ball. The names that begin with "plain" are no fault.
static func _held_kind(contacts: Array, way: Vector3) -> String:
	var faces := _against(contacts, way)
	for face in faces:
		if -face.dot(way) >= SQUARE_DOT:
			return "plain wall"
	for a in faces:
		for b in faces:
			if a.dot(b) < NOTCH_DOT:
				return "notch"
	for a in faces:
		for b in faces:
			if a.dot(b) < 0.7:
				return "plain corner"
	return "slanted face" if not faces.is_empty() else "nothing in front"


static func _not_plain(stops: Dictionary) -> Dictionary:
	var out := {}
	for kind: String in stops:
		if not kind.begins_with("plain"):
			out[kind] = stops[kind]
	return out


# Each key on its own, from rest where the ball stopped: which get it away, and how soon.
func _ways_out(held: Vector3, way: Vector3) -> PackedStringArray:
	var out := PackedStringArray()
	for turn: int in KEYS:
		var push := way.rotated(Vector3.UP, -turn * PI / 4.0)
		_game.player.reset_to(held, Vector3.ZERO)
		for tick in roundi(ESCAPE_S * _hz):
			_hold(push)
			await physics_frame
			if _game.player.body().global_position.distance_to(held) > ESCAPE_M:
				out.append("%s %.1f s" % [KEYS[turn], float(tick + 1) / _hz])
				break
	_source.hold = {}
	return out
