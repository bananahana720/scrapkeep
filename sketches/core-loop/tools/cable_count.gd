extends SceneTree

# Rides every cable of one park with the real ball in the real game and counts which balls the cable takes. Run headless with
# --fixed-fps equal to --hz: -- --stage=3 --hz=90 [--only=skip_cable,floor_zip] [--parts=around,wants,aside,chain].
#   around  from every side: the ball starts on the ground 18 m from the hoop, 16 ways round, and is steered at its middle;
#           once more past it, steered at a point beside the middle. 0 degrees is a ball that rolls the way the cable runs;
#   wants   lined up behind the hoop: slow to fast, in the middle and to both sides, straight and at 45 degrees. The straight
#           ones ride to the end;
#   aside   on the cable: Space, the stick aside, back, for a moment, wobbling, and forward with the camera turned. "ended" is a
#           ride that was over by itself. Told with the place where the ball rests ten seconds later (or --rest=2), and whether
#           the park goes on from there;
#   chain   from one hoop to the next: rides the first cable to its end and steers for the hoop that is nearest from there.
#   leaps   only when it is asked for: from the nearest pieces of ground round the hoop the ball really leaves, steered at the hoop:
#           rolling, with a jump and with a dash at the edge. Told with which cable took it, how it came past the hoop's plane,
#           and how long after the edge it stood on ground again.
# --out=x,y,z;x,y,z rides nothing: from each of these places the ball is pushed 8 ways for 30 s. Told with the seconds until it is where
# the park goes on, or null, where it ended, and how far it came at most.
# A cable's row ends with how far the ground lies below the hoop's middle.
# The last thing in a wants or chain row is how the ball first came past the hoop's plane, null if it never did: metres to the side of
# the hoop's middle and above it, and degrees off the cable's way, on the level and with the fall in it.
# The same file runs on a commit from before the change, so that the two counts can be laid side by side.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Activities := preload("res://src/world/activities.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const START_M := 18.0
const SIDES := 16
const SPEEDS := [14.0, 30.0]
const LINE_M := 12.0
const LINE_SPEEDS := [8.0, 14.0, 30.0, 50.0]
const GROUND_ABOVE_M := 5.0
const GROUND_BELOW_M := 14.0
const PAST := 0.7
const ARRIVED_M := 9.0
const SHARES := [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
const HOLD_S := 0.7
const TOUCH_S := 0.2
const END_S := 0.05
const CHAIN_M := 60.0
const CHAIN_S := 8.0
const LEAP_SPEEDS := [8.0, 14.0, 28.0]
const LEAP_KINDS := {"roll": {}, "jump": {"jump_pressed": true}, "dash": {"boost_pressed": true}}
const LEAP_PLACES := 6
const LEAP_NEAR_M := 160.0
const LEAP_APART_M := 35.0
const LEAP_S := 16.0
const EDGE_M := 4.0
const OUT_WAYS := 8
const OUT_S := 30.0

var _g
var _hz := 90
var _stage := 1
var _only := ""
var _parts := ["around", "wants", "aside", "chain"]
var _graph
var _outs: Array[Vector3] = []
var _rest_s := 10.0
var _past = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
		elif arg.begins_with("--stage="):
			_stage = int(arg.trim_prefix("--stage="))
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
		elif arg.begins_with("--rest="):
			_rest_s = float(arg.trim_prefix("--rest="))
		elif arg.begins_with("--out="):
			for place in arg.trim_prefix("--out=").split(";"):
				var at := place.split_floats(",")
				_outs.append(Vector3(at[0], at[1], at[2]))
		elif arg.begins_with("--parts="):
			_parts = Array(arg.trim_prefix("--parts=").split(","))
	_run.call_deferred()


func _run() -> void:
	seed(1)
	Engine.physics_ticks_per_second = _hz
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	_g.flow.enter_stage(_stage, Vector3.ZERO, false)
	for i in 240:
		await physics_frame
	_g.run.set_max_hp(99999.0)
	var park: String = _g.ctx.terrain.map().park["map"]
	_graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % park)
	for at in _outs:
		await _out(at)
	for c: Dictionary in _machines().cables if _outs.is_empty() else []:
		var id := String(c["spec"]["id"])
		if _only != "" and id not in _only.split(","):
			continue
		print("CABLE ", JSON.stringify([park, id, _row(c["from"]), _row(c["to"]), c["spec"]["radius"], rad_to_deg(atan2(_way(c).x, _way(c).z)),
			snappedf(c["from"].y - _g.ctx.terrain.height(c["from"].x, c["from"].z), 0.1)]))
		if "around" in _parts:
			await _around(id, c)
		if "wants" in _parts:
			await _wants(id, c)
		if "aside" in _parts:
			await _aside(id, c)
		if "leaps" in _parts:
			await _leaps(id, c)
		if "chain" in _parts:
			await _chain(id, c)
	print("COUNT DONE")
	quit()


func _around(id: String, c: Dictionary) -> void:
	var from: Vector3 = c["from"]
	for part in SIDES:
		var way := _way(c).rotated(Vector3.UP, TAU * part / SIDES)
		var start := _ground(from - way * START_M, from.y)
		for past: float in [0.0, PAST]:
			var mark := from + way.cross(Vector3.UP) * float(c["spec"]["radius"]) * past
			for speed: float in SPEEDS:
				if not start.is_finite():
					print("AROUND ", JSON.stringify([id, 360.0 * part / SIDES, past, speed, "no ground"]))
					continue
				await _put(start, _flat(mark - start) * speed)
				var took := await _taken(c, mark, 3.0 * START_M / speed)
				print("AROUND ", JSON.stringify([id, 360.0 * part / SIDES, past, speed, "taken" if took else "free", _row(start)]))


func _wants(id: String, c: Dictionary) -> void:
	var from: Vector3 = c["from"]
	for turn: float in [0.0, -PI / 4.0, PI / 4.0]:
		var way := _way(c).rotated(Vector3.UP, turn)
		for aside: float in [0.0, -0.6, 0.6]:
			var mark := from + _way(c).cross(Vector3.UP) * float(c["spec"]["radius"]) * aside
			for speed: float in LINE_SPEEDS:
				var start := _ground(mark - way * LINE_M, from.y)
				var on := "ground"
				if not start.is_finite():
					start = mark - way * LINE_M
					on = "air"
				await _put(start, way * speed)
				var took := await _taken(c, mark, 3.0 * LINE_M / speed)
				var arrived = null
				if took and turn == 0.0 and aside == 0.0:
					arrived = await _rides_out(c)
				print("WANTS ", JSON.stringify([id, rad_to_deg(turn), aside, speed, on, "taken" if took else "free", arrived, _past]))


func _aside(id: String, c: Dictionary) -> void:
	var way := _way(c)
	for share: float in SHARES:
		for how: String in ["space", "left", "right", "back", "touch", "wobble", "look"]:
			if how in ["touch", "wobble", "look"] and share != 0.5:
				continue
			if not await _board(c):
				print("ASIDE ", JSON.stringify([id, share, how, "not boarded"]))
				continue
			var ride = _g.world.ride
			while _g.world.ride == ride and ride.time < ride.flight * share:
				await physics_frame
			if _g.world.ride != ride:
				print("ASIDE ", JSON.stringify([id, share, how, "ended before", null, null, [_row(_ball())]]))
				continue
			var speed: float = _g.player.state.velocity.length()
			var off := await _pushes(how, way, ride)
			var kept: float = _g.player.state.velocity.length()
			_g.player.source.hold = {}
			var rest = null
			if off and how != "look":
				for i in int(_rest_s * _hz):
					await physics_frame
				rest = [_row(_ball()), _leads_on(_ball()), _g.player.state.on_floor()]
			print("ASIDE ", JSON.stringify([id, share, how, ("ended" if _ended(ride) else "off") if off else "on", snappedf(speed, 0.1), snappedf(kept, 0.1), rest]))


# Over by itself, at the cable's end or against something solid, not because the rider let go.
func _ended(ride) -> bool:
	return ride.active or ride.time >= ride.flight - END_S


# Whether the ride ended while the stick was held.
func _pushes(how: String, way: Vector3, ride) -> bool:
	var sideways := {"left": Vector2(-1.0, 0.0), "right": Vector2(1.0, 0.0), "back": Vector2(0.0, -1.0), "touch": Vector2(0.0, -1.0)}
	var ticks := int(HOLD_S * _hz)
	if how == "space":
		_g.player.source.press = {"jump_pressed": true}
	for i in ticks:
		var t := float(i) / _hz
		var stick: Vector2 = sideways.get(how, Vector2(0.0, 1.0))
		if how == "touch" and t > TOUCH_S:
			stick = Vector2.ZERO
		elif how == "wobble":
			stick = Vector2(1.0 if fmod(t, 0.4) < 0.2 else -1.0, 0.3 if fmod(t, 0.8) < 0.4 else 1.0)
		_g.camera.snap(way.rotated(Vector3.UP, PI * 0.5) if how == "look" else way)
		_g.player.source.hold = {"move": stick} if how != "space" else {}
		await physics_frame
		if _g.world.ride != ride:
			return true
	return false


func _chain(id: String, c: Dictionary) -> void:
	var next := {}
	var near := CHAIN_M
	for other: Dictionary in _machines().cables:
		if other != c and (other["from"] as Vector3).distance_to(c["to"]) < near and other["spec"]["id"] != id:
			near = (other["from"] as Vector3).distance_to(c["to"])
			next = other
	if next.is_empty():
		return
	for speed: float in LINE_SPEEDS:
		for lean: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			var boarded := await _board(c, speed)
			var first = _g.world.ride
			while boarded and _g.world.ride == first:
				_steer_at(c["to"])
				await physics_frame
			var took := false
			var arrived = null
			if boarded:
				took = _g.world.ride != null
				_past = null
				for i in int(CHAIN_S * _hz):
					if took:
						break
					# On to the hoop, a little beside its middle, and through it once it is near.
					var mark: Vector3 = next["from"] + _way(next).cross(Vector3.UP) * float(next["spec"]["radius"]) * lean * 0.08
					_steer_at(mark if Vector2(mark.x - _ball().x, mark.z - _ball().z).length() > 6.0 else mark + _way(next) * 20.0)
					await _tick(next)
					took = _g.world.ride != null
				if took:
					arrived = await _rides_out(next)
			print("CHAIN ", JSON.stringify([id, next["spec"]["id"], speed, lean, boarded, took, arrived, _past]))


func _leaps(id: String, c: Dictionary) -> void:
	for place in _grounds_near(c["from"]):
		for speed: float in LEAP_SPEEDS:
			for kind: String in LEAP_KINDS:
				await _put(place + Vector3.UP * (Tuning.RADIUS + 0.1), _flat(c["from"] - place) * speed)
				_past = null
				var left := -1
				var after = null
				for i in int(LEAP_S * _hz):
					var to: Vector3 = c["from"] - _ball()
					var way := _flat(to) if Vector2(to.x, to.z).length() > EDGE_M and _past == null else _flat(_g.player.state.velocity)
					_g.camera.snap(way)
					_g.player.source.hold = {"move": Vector2(0.0, 1.0)}
					var ahead := _ball() + way * EDGE_M
					if left < 0 and _g.ctx.terrain.height(ahead.x, ahead.z) < _ball().y - EDGE_M:
						left = i
						_g.player.source.press = LEAP_KINDS[kind].duplicate()
					await _tick(c)
					if _g.world.ride != null:
						break
					if left >= 0 and i > left + _hz / 2 and _g.player.state.on_floor() and _ball().y > _g.ctx.terrain.map().sky_below():
						after = snappedf(float(i - left) / _hz, 0.1)
						break
				var took = null
				for other: Dictionary in _machines().cables:
					if _g.world.ride != null and (other["from"] as Vector3).is_equal_approx(_g.world.ride.cable_from) and (other["to"] as Vector3).is_equal_approx(_g.world.ride.cable_to):
						took = other["spec"]["id"]
				print("LEAPS ", JSON.stringify([id, _row(place), speed, kind, took, _past, left >= 0, after, _row(_ball())]))


# The nearest ground above the net that leads on, each piece well apart from the next.
func _grounds_near(at: Vector3) -> Array[Vector3]:
	var all := []
	for n: int in _graph.disc_nodes(Vector2(at.x, at.z), LEAP_NEAR_M):
		if _graph.flags(n) & ParkGraph.OPEN != 0 and is_finite(_graph.d_land[n]) and _graph.position(n).y > _g.ctx.terrain.map().sky_below():
			all.append([_graph.position(n).distance_to(at), n])
	all.sort()
	var out: Array[Vector3] = []
	for row: Array in all:
		var p: Vector3 = _graph.position(row[1])
		if out.size() < LEAP_PLACES and out.all(func(o: Vector3) -> bool: return o.distance_to(p) > LEAP_APART_M):
			out.append(p)
	return out


func _out(at: Vector3) -> void:
	for part in OUT_WAYS:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * part / OUT_WAYS)
		await _put(at + Vector3.UP * 0.2, Vector3.ZERO)
		var after = null
		var most := 0.0
		for i in int(OUT_S * _hz):
			_g.camera.snap(way)
			_g.player.source.hold = {"move": Vector2(0.0, 1.0)}
			await physics_frame
			most = maxf(most, _ball().distance_to(at))
			if _g.player.state.on_floor() and _leads_on(_ball()):
				after = snappedf(float(i) / _hz, 0.1)
				break
		print("OUT ", JSON.stringify([_row(at), 45 * part, after, _row(_ball()), snappedf(most, 0.1)]))


# Puts the ball right behind the hoop on its way through.
func _board(c: Dictionary, speed := 20.0) -> bool:
	var start := _ground(c["from"] - _way(c) * LINE_M, c["from"].y)
	if start.is_finite():
		await _put(start, _way(c) * speed)
		if await _taken(c, c["from"], 3.0 * LINE_M / speed):
			return true
	# A hoop too high for a ball that comes along the ground.
	await _put(c["from"] - _way(c) * 2.0, _way(c) * speed + Vector3.UP)
	for i in _hz / 2:
		_g.camera.snap(_way(c))
		_g.player.source.hold = {"move": Vector2(0.0, 1.0)}
		await physics_frame
		if _g.world.ride != null:
			return true
	return false


func _taken(c: Dictionary, mark: Vector3, seconds: float) -> bool:
	_past = null
	var way := _flat(mark - _ball())
	for i in int(seconds * _hz):
		if Vector2(mark.x - _ball().x, mark.z - _ball().z).length() > 4.0 and _flat(mark - _ball()).dot(way) > 0.0:
			way = _flat(mark - _ball())
		_g.camera.snap(way)
		_g.player.source.hold = {"move": Vector2(0.0, 1.0)}
		await _tick(c)
		if _g.world.ride != null:
			return true
	return false


# One tick, and how the ball came past the hoop's plane in it.
func _tick(c: Dictionary) -> void:
	var was := _ball()
	await physics_frame
	var now := _ball()
	var way := _way(c)
	var behind: float = (was - c["from"]).dot(way)
	var beyond: float = (now - c["from"]).dot(way)
	if _past == null and behind < 0.0 and beyond >= 0.0:
		var off: Vector3 = was.lerp(now, behind / (behind - beyond)) - c["from"]
		_past = [snappedf(off.dot(way.cross(Vector3.UP)), 0.1), snappedf(off.y, 0.1),
			roundi(rad_to_deg(_flat(now - was).angle_to(way))), roundi(rad_to_deg((now - was).angle_to(way)))]


func _rides_out(c: Dictionary) -> bool:
	var ride = _g.world.ride
	while ride != null and _g.world.ride == ride:
		_steer_at(c["to"])
		await physics_frame
	var arrived := _ball().distance_to(c["to"]) < ARRIVED_M
	# Until no cable takes this ball as one handed on.
	for i in int(1.2 * _hz):
		await physics_frame
	return arrived


func _steer_at(mark: Vector3) -> void:
	_g.camera.snap(_flat(mark - _ball()))
	_g.player.source.hold = {"move": Vector2(0.0, 1.0)}


# A ball that has left the park since the last row is told, and the park is entered again.
func _put(at: Vector3, velocity: Vector3) -> void:
	if not _here():
		print("LEFT ", JSON.stringify([_g.run.stage, _g.flow.state_name(), _row(_ball())]))
		_g.flow.enter_stage(_stage, Vector3.ZERO, false)
		for i in 240:
			await physics_frame
	_g.world.ride = null
	for c: Dictionary in _machines().cables:
		c["rest"] = 0.0
	_g.player.source.press = {}
	_g.player.source.hold = {}
	_g.player.reset_to(at, velocity)
	_g.camera.snap(_flat(velocity))


# The ground under a point near a hoop, seen from a little above the hoop's middle, or INF.
func _ground(at: Vector3, middle: float) -> Vector3:
	var top := Vector3(at.x, middle + GROUND_ABOVE_M, at.z)
	var ray := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (GROUND_ABOVE_M + GROUND_BELOW_M), Augments.WORLD_MASK)
	var hit: Dictionary = _g.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit["position"] + Vector3.UP * (Tuning.RADIUS + 0.1) if not hit.is_empty() and hit["normal"].y > 0.6 else Vector3.INF


# Whether the park goes on from the ground here.
func _leads_on(p: Vector3) -> bool:
	for n: int in _graph.disc_nodes(Vector2(p.x, p.z), 8.0):
		if _graph.flags(n) & ParkGraph.OPEN != 0 and is_finite(_graph.d_land[n]) and absf(_graph.position(n).y - p.y) < 6.0:
			return true
	return false


func _here() -> bool:
	return _g.run.stage == _stage and _g.world.contraptions.has(_stage) and _g.flow.state in [_g.flow.STAGE, _g.flow.BEACON]


func _machines() -> Node:
	return _g.world.contraptions[_stage]


func _ball() -> Vector3:
	return _g.player.ball_position()


func _way(c: Dictionary) -> Vector3:
	return _flat((c["to"] as Vector3) - (c["from"] as Vector3))


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


func _row(v: Vector3) -> Array:
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)]
