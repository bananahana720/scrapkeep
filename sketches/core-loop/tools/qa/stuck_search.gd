extends SceneTree

# Finds the places in a park where a ball stops or cannot get away. Boots the real Game on the park, without enemies, and
# changes nothing in it. Always start it with --headless --audio-driver Dummy --fixed-fps 15 (six 90 Hz ticks a frame).
#
#   --map=park_dam --out=a.json [--shard=0/4] [--balls=250] [--budget=600] [--from=0] [--starts=starts.tsv]
#       Search. A crowd of the game's own ball bodies (rigid_ball.gd, no pilot kit) rides at once; they do not touch
#       each other. The park stands still meanwhile. Rides come in a mixed order, so a part of them covers all ground.
#   --map=park_dam --at=x,y,z --dir=0..7 --speed=14 [--velocity=x,y,z]
#       One ride with the real player ball in the running park. dir 0 is east (+x), 2 south (+z), 4 west, 6 north.
#   --merge=a.json,b.json --out=groups.json [--starts=starts.tsv]
#       Puts the finds of all parts into groups of 6 m. With the starts it also names those that no ride left.
#   --map=park_dam --replay=groups.json --out=real.json [--shard=0/4] [--top=60] [--only=g1,g2]
#       Repeats each group with the real player ball and keeps the ride that shows it.
#   --map=park_dam --places=places.json --out=again.json [--shard=0/4] [--only=dam1,dam2]
#       Repeats places of an older report, each in a park entered anew: [{id, at, dir, speed, velocity, was}]. A start in
#       the ground or more than 1 m above it goes to 1.05 m above it. A place that does not show itself is ridden twice
#       more, 1 m to either side.
#   --map=park_dam --drawn=again.json --out=drawn.json
#       Compares the solid ground with what is drawn within 3 m of each find: [{id, find}].
#   --map=park_dam --same=24
#       Rides the same starts with the real player ball and with a crowd ball and says how far apart they are.
#   --map=park_dam --plant=1
#       The proof: digs a pit and a hole into the loaded ground and lays a lip on it. Ends red if the search misses one,
#       or finds something there without them.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const RigidBall := preload("res://src/movement/rigid_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Drawn := preload("res://tools/qa/drawn_without_body.gd")

const GRID_M := 15.0
const DIRS := 8
const SPEEDS := [0.0, 14.0, 30.0]
const RIDE_S := 20.0
const SLOW_MPS := 1.0
const SLOW_S := 3.0
const ESCAPE_S := 3.0
const ESCAPE_M := 5.0
const PEN_S := 6.0
const LOSS_S := 0.1
const LOSS := 0.5
const LOSS_FROM_MPS := 7.0
# A ball that comes down this fast onto a slope loses speed as it must.
const LANDING_MPS := 5.0
const TURNS_MPS := 10.0
const MAX_LIFT_M := 1.0
const MAX_SLOPE_DEG := 45.0
const STEEP_Y := 0.707
# A face this square to the stick stops the ball plainly.
const SQUARE_DOT := 0.82
# Two faces that stand closer to each other than about 75 degrees make a notch. A wider corner is plain.
const NOTCH_DOT := -0.26
# An obstacle no higher than this over the ball's foot is a lip, not a wall.
const LIP_M := 0.7
const BELOW_M := 1.5
const OUT_M := 30.0
const GROUP_M := 6.0
const LAYERS := 12
const BASIN_M := 25.0
const JUMP_M := 8.0
const WORLD := 1
const WAYS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]


class Rider:
	var ball: RigidBody3D
	var state
	var intent
	var job := {}
	var live := false
	var ticks := 0
	var escaping := false
	var tries: Array = []
	var try_ticks := 0
	var held_at := Vector3.ZERO
	var held: Array = []
	var why := ""
	var slow := 0
	var pen_at := Vector3.ZERO
	var pen := 0
	var far := 0.0
	var moves := PackedVector3Array()
	var floors := PackedByteArray()
	var bumps: Array = []
	var trail: Array = []
	var quiet := 0
	var under := false
	var last := Vector3.ZERO
	var way := Vector3.ZERO


var _set := {}
var _game
var _terrain
var _space: PhysicsDirectSpaceState3D
var _rect := Rect2()
var _hz := 90
var _riders: Array = []
var _jobs: Array = []
var _next := 0
var _start_count := 0
var _stage := 0
var _finds: Array = []
var _tally := {}
var _reach := {}
var _source := Intent.Scripted.new()
var _real := false
var _t0 := 0
var _stopping := false
var _own_us := 0
var _ball_ticks := 0


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			_set[arg.get_slice("=", 0).substr(2)] = arg.substr(arg.find("=") + 1)
	if _set.has("merge") and _set.has("out"):
		quit(_merge(String(_set["merge"]).split(",", false), String(_set["out"])))
		return
	if not _set.has("map") or not (_set.has("out") or _set.has("at") or _set.has("same") or _set.has("plant")):
		printerr("stuck_search: see the first lines of tools/qa/stuck_search.gd")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	if not await _boot(String(_set["map"])):
		quit(2)
		return
	var code := 0
	if _set.has("plant"):
		code = await _prove()
	elif _set.has("at"):
		var p := String(_set["at"]).split_floats(",")
		_real = true
		var job := {"at": Vector3(p[0], p[1], p[2]), "dir": int(_set.get("dir", "0")), "speed": float(_set.get("speed", "0"))}
		if _set.has("velocity"):
			var v := String(_set["velocity"]).split_floats(",")
			job["velocity"] = Vector3(v[0], v[1], v[2])
		await _ride_real(job)
		for f in _finds:
			print("find: %s" % JSON.stringify(f))
		print("stuck_search: %d finds, ride %s" % [_finds.size(), _tally])
	elif _set.has("same"):
		await _compare(int(_set["same"]))
	elif _set.has("replay"):
		code = await _replay()
	elif _set.has("places"):
		await _again()
	elif _set.has("drawn"):
		await _against_the_drawing()
	else:
		var starts := _starts(float(_set.get("grid", str(GRID_M))))
		if _set.has("starts"):
			_print_starts(starts, String(_set["starts"]))
		_start_count = starts.size()
		_jobs = _all_jobs(starts)
		await _search(int(_set.get("balls", "250")), float(_set.get("budget", "0")))
		_write(String(_set["out"]))
	quit(code)


func _wall_s() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0


func _boot(map_id: String) -> bool:
	var stage := 0
	for row in ParkDefs.DEFS:
		if String(row.get("map", "")) == map_id:
			stage = int(row["stage"])
	if stage == 0:
		printerr("stuck_search: %s is not a park" % map_id)
		return false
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
	_stage = stage
	_terrain = _game.ctx.terrain
	await _enter(stage != 1)
	_hz = Engine.physics_ticks_per_second
	_rect = _terrain.map().play_rect
	_space = _game.player.body().get_world_3d().direct_space_state
	print("stuck_search: %s stands after %.0f s, %d Hz, play rect %s" % [_terrain.map().title, _wall_s(), _hz, _rect])
	return true


# The park as it stands on arrival. Entered anew, all that broke in it is whole again.
func _enter(anew := true) -> void:
	if anew:
		_game.flow.enter_stage(_stage, Vector3.ZERO, false)
	var waited := 0
	while waited < 3000 and not (_terrain.rows_ready(_stage) and _terrain.is_ready(_stage) and _in_park()):
		await process_frame
		waited += 1
	if _game.presentation.park_props != null:
		_game.presentation.park_props.finish()
	for i in 60:
		await physics_frame


func _in_park() -> bool:
	return _game.flow.stage() == _stage and _game.flow.state_name() == "stage"


# --- starts -----------------------------------------------------------------------------------------------------------

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD)
	q.hit_back_faces = false
	q.exclude = [_game.player.body().get_rid()]
	return _space.intersect_ray(q)


# The lowest ground at this place, open pits counted in.
func _bed(x: float, z: float) -> float:
	var hole: float = _terrain.hole_floor_at(x, z)
	return _terrain.floor_height(x, z) if is_nan(hole) else hole


# Every surface over every grid point: the ground and whatever stands or hangs over it.
func _starts(step: float) -> Array:
	var out := []
	var left := {"steep": 0, "no room": 0, "off the ground": 0, "under the ground": 0}
	var x := _rect.position.x + step * 0.5
	while x < _rect.end.x:
		var z := _rect.position.y + step * 0.5
		while z < _rect.end.y:
			var y := 600.0
			for layer in LAYERS:
				var hit := _ray(Vector3(x, y, z), Vector3(x, -700.0, z))
				if hit.is_empty():
					break
				y = hit.position.y - 0.25
				var start := _start_on(hit)
				if start.has("no"):
					left[start.no] += 1
					continue
				start["id"] = out.size()
				out.append(start)
			z += step
		x += step
	print("stuck_search: %d starts on a %.0f m grid, left out %s" % [out.size(), step, left])
	return out


func _start_on(hit: Dictionary) -> Dictionary:
	var n: Vector3 = hit.normal
	var slope := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	if slope > MAX_SLOPE_DEG:
		return {"no": "steep"}
	var at: Vector3 = hit.position + n * (Tuning.RADIUS + 0.05)
	if hit.position.y < _bed(at.x, at.z) - BELOW_M:
		return {"no": "under the ground"}
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = WORLD
	q.transform = Transform3D(Basis.IDENTITY, at)
	if not _space.intersect_shape(q, 1).is_empty():
		return {"no": "no room"}
	var under := _ray(at, at + Vector3.DOWN * 40.0)
	var lift: float = INF if under.is_empty() else at.y - under.position.y - Tuning.RADIUS
	if lift > MAX_LIFT_M:
		return {"no": "off the ground"}
	return {"at": at, "ground": hit.position.y, "slope": slope, "normal": n, "lift": lift,
		"over": hit.position.y - _terrain.floor_height(at.x, at.z), "on": _name_of(hit.collider)}


func _print_starts(starts: Array, path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("id\tx\tz\tground_y\tslope_deg\tlift_m\tover_terrain_m\ton")
	for s in starts:
		f.store_line("%d\t%.1f\t%.1f\t%.2f\t%.1f\t%.2f\t%.1f\t%s" % [s.id, s.at.x, s.at.z, s.ground, s.slope, s.lift, s.over, s.on])
	f.close()


# Every ride, in an order that looks random and is the same in every run. A shard takes every n-th.
func _all_jobs(starts: Array) -> Array:
	var shard := String(_set.get("shard", "0/1")).split("/")
	var order := []
	for s in starts:
		for d in DIRS:
			for k in SPEEDS.size():
				var key: int = s.id * DIRS * SPEEDS.size() + d * SPEEDS.size() + k
				order.append(Vector2i(rand_from_seed(key * 7919 + 17)[0], key))
	order.sort()
	var out := []
	for i in order.size():
		if i % int(shard[1]) != int(shard[0]):
			continue
		var key: int = order[i].y
		var s: Dictionary = starts[key / (DIRS * SPEEDS.size())]
		out.append({"at": s.at, "normal": s.normal, "start": s.id, "dir": (key / SPEEDS.size()) % DIRS, "speed": SPEEDS[key % SPEEDS.size()]})
	_next = int(_set.get("from", "0"))
	return out


# --- the crowd --------------------------------------------------------------------------------------------------------

func _still(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children():
		_still(child)


func _search(count: int, budget_s: float) -> void:
	_game.player.set_frozen(true)
	_still(_game)
	for i in mini(count, _jobs.size() - _next):
		var r := Rider.new()
		r.state = BallState.new()
		r.intent = Intent.new()
		r.ball = RigidBall.new()
		r.ball.name = "Ball%d" % i
		r.ball.setup(_game.tuning, r.state)
		r.ball.intent = r.intent
		root.add_child(r.ball)
		r.ball.set_active(true)
		r.ball.set_physics_process(false)
		# The ball casts its ground probe itself on every tick. Left on, the engine casts it a second time.
		for probe in r.ball.find_children("*", "ShapeCast3D", false, false):
			probe.enabled = false
		_riders.append(r)
	print("stuck_search: %d rides from number %d, %d balls" % [_jobs.size() - _next, _next, _riders.size()])
	var first := _next
	var began := _wall_s()
	var said := began
	_stopping = false
	while true:
		_stopping = _stopping or (budget_s > 0.0 and _wall_s() - began > budget_s)
		var live := 0
		var t := Time.get_ticks_usec()
		for r: Rider in _riders:
			if not r.live and not _stopping and _next < _jobs.size():
				_seat(r, _jobs[_next])
				_next += 1
			if r.live:
				live += 1
				_step(r)
		_own_us += Time.get_ticks_usec() - t
		_ball_ticks += live
		if live == 0:
			break
		if _wall_s() - said > 60.0:
			said = _wall_s()
			print("stuck_search: %d rides begun, %d finds, %.0f s" % [_next - first, _finds.size(), said])
			if _set.has("out"):
				_write(String(_set["out"]))
		await physics_frame
	for r: Rider in _riders:
		r.ball.queue_free()
	_riders.clear()
	print("stuck_search: %d ball ticks, %.0f us each, %.0f of it the watching" % [_ball_ticks, (_wall_s() - began) * 1e6 / maxi(1, _ball_ticks), float(_own_us) / maxi(1, _ball_ticks)])
	print("stuck_search: rides %d to %d done in %.0f s: %s" % [first, _next, _wall_s() - began, _tally])


static func way_of(dir: int) -> Vector3:
	var a := TAU * float(dir) / float(DIRS)
	return Vector3(cos(a), 0.0, sin(a))


func _seat(r: Rider, job: Dictionary) -> void:
	r.job = job
	r.live = true
	r.ticks = 0
	r.escaping = false
	r.why = ""
	r.slow = 0
	r.pen = 0
	r.far = 0.0
	r.quiet = 0
	r.under = false
	r.bumps.clear()
	r.trail.clear()
	r.moves.resize(maxi(1, roundi(LOSS_S * _hz)))
	r.moves.fill(Vector3.ZERO)
	r.floors.resize(r.moves.size())
	r.floors.fill(0)
	r.pen_at = job.at
	r.last = job.at
	var way := way_of(job.dir)
	var n: Vector3 = job.get("normal", Vector3.UP)
	var velocity: Vector3 = (way - n * way.dot(n)).normalized() * float(job.speed)
	if job.has("velocity"):
		velocity = job.velocity
	if _real:
		_game.player.reset_to(job.at, velocity)
	else:
		r.state.reset()
		r.ball.angular_velocity = Vector3.ZERO
		r.ball.teleport(job.at, velocity)
	_hold(r, way)


func _hold(r: Rider, way: Vector3) -> void:
	r.way = way
	if _real:
		_game.camera.yaw = atan2(-way.x, -way.z)
		_source.hold = {"move": Vector2(0.0, 1.0)}
	else:
		r.intent.move = Vector2(0.0, 1.0)
		r.ball.drive_basis = Basis(Vector3.UP.cross(-way), Vector3.UP, -way)


func _end(r: Rider, how: String) -> void:
	_tally[how] = int(_tally.get(how, 0)) + 1
	r.live = false
	r.job["how"] = how
	r.job["trail"] = r.trail.duplicate()
	if r.job.has("start"):
		_reach[r.job.start] = maxf(float(_reach.get(r.job.start, 0.0)), r.far)


func _step(r: Rider) -> void:
	r.ticks += 1
	if _real:
		_hold(r, r.way)
		_game.player.grant_immunity(1.0)
		if _game.flow.stage() != _stage or _game.flow.state_name() == "launch":
			_end(r, "out of the park by its exit")
			return
	if r.ticks <= 3:
		return
	var at: Vector3 = r.ball.global_position
	var v: Vector3 = r.ball.linear_velocity
	if at.distance_to(r.last) > JUMP_M:
		if _real:
			_find(r, "put back", r.last, [])
		_end(r, "put back")
		return
	r.last = at
	if r.ticks % 9 == 0:
		if not _rect.grow(OUT_M).has_point(Vector2(at.x, at.z)):
			_end(r, "left the park")
			return
		if at.y < _bed(at.x, at.z) - BELOW_M:
			# With a floor under it the ball rides on: a pit that nobody drew still has to show whether it lets go.
			var falls := _ray(at, at + Vector3.DOWN * 60.0).is_empty()
			if falls or not r.under:
				_find(r, "below" if falls else "below, on a floor", at, _contacts(r))
			r.under = true
			if falls:
				_end(r, "below the ground")
				return
		r.far = maxf(r.far, at.distance_to(r.job.at))
	if r.escaping:
		_escape(r, at)
		return
	if r.ticks % 45 == 0:
		r.trail.append([at, v])
	_watch_loss(r, at, v)
	r.slow = r.slow + 1 if v.length() < SLOW_MPS else 0
	if at.distance_to(r.pen_at) > ESCAPE_M:
		r.pen_at = at
		r.pen = 0
	r.pen += 1
	if r.slow >= SLOW_S * _hz or r.pen >= PEN_S * _hz:
		r.why = "stopped" if r.slow >= SLOW_S * _hz else "penned"
		r.escaping = true
		r.held_at = at
		r.held = _contacts(r)
		r.tries = [4, 2, 6, 3, 5, 1, 7, 0].map(func(turn): return (turn + int(r.job.dir)) % DIRS)
		r.try_ticks = 0
		_hold(r, way_of(r.tries.pop_front()))
	elif r.ticks >= RIDE_S * _hz:
		_end(r, "rode on")


func _escape(r: Rider, at: Vector3) -> void:
	if at.distance_to(r.held_at) > ESCAPE_M:
		if r.why == "stopped":
			var kind := _held_by(r)
			if kind.begins_with("plain"):
				_end(r, kind)
				return
			_find(r, kind, r.held_at, r.held)
			_end(r, kind)
		else:
			_end(r, "penned, got away")
		return
	r.try_ticks += 1
	if r.try_ticks < ESCAPE_S * _hz:
		return
	r.try_ticks = 0
	if r.tries.is_empty():
		_find(r, "trapped", r.held_at, r.held)
		_end(r, "trapped")
		return
	_hold(r, way_of(r.tries.pop_front()))


# What stopped a ball that could roll away again. A steep face square to the stick is a plain wall.
func _held_by(r: Rider) -> String:
	var way := way_of(r.job.dir)
	var against: Array[Vector3] = []
	var slope := false
	for c in r.held:
		var flat := Vector3(c.n.x, 0.0, c.n.z)
		if flat.length() < 0.1 or -flat.normalized().dot(way) < 0.2:
			continue
		if c.n.y > STEEP_Y:
			slope = true
			continue
		if _is_lip(c, r.held_at, way):
			return "lip"
		if -flat.normalized().dot(way) >= SQUARE_DOT:
			return "plain wall"
		against.append(flat.normalized())
	for a in against:
		for b in against:
			if a.dot(b) < NOTCH_DOT:
				return "notch"
	for a in against:
		for b in against:
			if a.dot(b) < 0.7:
				return "plain corner"
	if not against.is_empty():
		return "slanted face"
	return "slope" if slope else "nothing in front"


# True when what the ball touches is hardly higher than its foot, there and further on.
func _is_lip(c: Dictionary, at: Vector3, way: Vector3) -> bool:
	if c.p.y > at.y - Tuning.RADIUS + LIP_M:
		return false
	var into := -Vector3(c.n.x, 0.0, c.n.z).normalized()
	if into == Vector3.ZERO:
		into = way
	for ahead in [0.1, 0.4, 1.5]:
		var p: Vector3 = c.p + into * ahead
		var top := _ray(Vector3(p.x, at.y + 6.0, p.z), Vector3(p.x, at.y - 4.0, p.z))
		if not top.is_empty() and top.position.y > at.y - Tuning.RADIUS + LIP_M:
			return false
	return true


func _watch_loss(r: Rider, at: Vector3, v: Vector3) -> void:
	var size := r.moves.size()
	var slot := r.ticks % size
	var was := r.moves[slot]
	var on_floor := r.floors[slot] == 1
	var last := r.moves[(slot + size - 1) % size]
	var speed := Vector2(v.x, v.z).length()
	var before := Vector2(was.x, was.z).length()
	if Vector2(last.x, last.z).length() - speed > 1.0:
		for c in _contacts(r):
			c["tick"] = r.ticks
			c["ball"] = at
			c["move"] = last
			r.bumps.append(c)
	r.moves[slot] = v
	r.floors[slot] = 1 if r.state.grounded else 0
	r.quiet = maxi(0, r.quiet - 1)
	if before < LOSS_FROM_MPS or speed > before * (1.0 - LOSS) or not on_floor or r.quiet > 0 or r.ticks <= size + 3:
		return
	r.quiet = _hz
	var seen: Array = r.bumps.filter(func(c): return r.ticks - int(c.tick) <= size)
	r.bumps.clear()
	var lip := false
	for c in seen:
		if c.n.y > 0.5 and c.move.y < -LANDING_MPS:
			_tally["loss at a landing"] = int(_tally.get("loss at a landing", 0)) + 1
			return
		var way := Vector3(c.move.x, 0.0, c.move.z).normalized()
		if c.n.y > 0.97 or Vector3(c.n.x, 0.0, c.n.z).normalized().dot(way) > -0.1:
			continue
		if not _is_lip(c, c.ball, way):
			_tally["loss at a wall or slope"] = int(_tally.get("loss at a wall or slope", 0)) + 1
			return
		lip = true
	_find(r, "speed lost at a lip" if lip else "speed lost, nothing there", at, seen, [before, speed])


func _contacts(r: Rider) -> Array:
	var out := []
	var body := PhysicsServer3D.body_get_direct_state(r.ball.get_rid())
	for i in (body.get_contact_count() if body != null else 0):
		var other := body.get_contact_collider_object(i)
		var name := _name_of(other)
		if other is CollisionObject3D:
			var co := other as CollisionObject3D
			var holder := co.shape_owner_get_owner(co.shape_find_owner(body.get_contact_collider_shape(i)))
			if other.name == &"TileAll":
				name = name.replace("TileAll", _tile_at(body.get_contact_local_position(i)))
			elif holder is Node and holder != co and co.get_shape_owners().size() > 1:
				name += ":" + String((holder as Node).name)
		out.append({"n": body.get_contact_local_normal(i), "p": body.get_contact_local_position(i), "who": name, "file": _file_of(other)})
	return out


# The ground is one body of 100 tiles. Its shapes have no names of their own.
static func _tile_at(p: Vector3) -> String:
	return "Tile%d_%d" % [floori((p.x + ParkTerrain.HALF) / ParkTerrain.TILE_M), floori((p.z + ParkTerrain.HALF) / ParkTerrain.TILE_M)]


func _name_of(other: Object) -> String:
	if not (other is Node):
		return "?"
	return String((other as Node).get_path()).trim_prefix(String(_game.get_path()) + "/")


# The script of the nearest node over this body that has one: who built it.
func _file_of(other: Object) -> String:
	var node := other as Node
	while node != null and node != _game:
		var script := node.get_script() as Script
		if script != null and script.resource_path != "":
			return script.resource_path.trim_prefix("res://")
		node = node.get_parent()
	return ""


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _find(r: Rider, kind: String, at: Vector3, contacts: Array, speeds := []) -> void:
	var row := {"kind": kind, "at": _v(at), "t": snappedf(float(r.ticks) / _hz, 0.1), "start": _v(r.job.at), "normal": _v(r.job.get("normal", Vector3.UP)),
		"start_id": r.job.get("start", -1), "dir": r.job.dir, "speed": r.job.speed, "over_m": snappedf(at.y - Tuning.RADIUS - _bed(at.x, at.z), 0.1),
		"contacts": contacts.map(func(c): return {"n": _v(c.n), "p": _v(c.p), "who": c.who, "file": c.file})}
	if not speeds.is_empty():
		row["speeds"] = [snappedf(speeds[0], 0.1), snappedf(speeds[1], 0.1)]
	# Where it was one to two seconds before: a shorter way to the same place.
	var back := r.trail.size() - (3 if kind.begins_with("speed") else 3 + int(SLOW_S * 2.0))
	if back >= 0:
		row["near"] = [_v(r.trail[back][0]), _v(r.trail[back][1])]
	_finds.append(row)


func _write(path: String) -> void:
	var out := {"map": _set["map"], "shard": _set.get("shard", "0/1"), "starts": _start_count, "from": int(_set.get("from", "0")),
		"next": _next, "of": _jobs.size(), "tally": _tally, "finds": _finds, "reach": _reach}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()


# --- the real player ball ----------------------------------------------------------------------------------------------

func _ride_real(job: Dictionary) -> void:
	var r := Rider.new()
	r.ball = _game.player.body()
	r.state = _game.player.state
	_seat(r, job)
	while r.live:
		await physics_frame
		_step(r)
	if r.job["how"] == "trapped":
		_finds[-1]["jump_frees"] = await _jump_out(r)
	_source.hold = {}


# Whether a jump gets a trapped ball out: one jump in each direction.
func _jump_out(r: Rider) -> bool:
	for d in DIRS:
		_hold(r, way_of(d))
		_source.press = {"jump_pressed": true}
		for i in roundi(1.5 * _hz):
			_source.hold["jump_held"] = i < 0.3 * _hz
			await physics_frame
			_hold(r, r.way)
			if r.ball.global_position.distance_to(r.held_at) > ESCAPE_M:
				return true
	return false


func _compare(count: int) -> void:
	_jobs = _all_jobs(_starts(GRID_M)).slice(0, count)
	_real = true
	var real := []
	for job in _jobs:
		if not _in_park():
			await _enter()
		await _ride_real(job)
		real.append(job.duplicate())
	_real = false
	await _search(count, 0.0)
	var apart := {2: [], 6: [], 12: []}
	var same := 0
	for i in count:
		same += 1 if real[i].how == _jobs[i].how else 0
		for k: int in apart:
			if mini(real[i].trail.size(), _jobs[i].trail.size()) > k:
				apart[k].append(real[i].trail[k][0].distance_to(_jobs[i].trail[k][0]))
		print("start %s dir %d %.0f m/s: real %s, crowd %s" % [_jobs[i].at, _jobs[i].dir, _jobs[i].speed, real[i].how, _jobs[i].how])
	for k in apart:
		apart[k].sort()
		if not apart[k].is_empty():
			print("after %.1f s: half of the pairs within %.1f m, nine of ten within %.1f m, %d pairs" % [(k + 1) * 45.0 / _hz,
				apart[k][apart[k].size() / 2], apart[k][int(apart[k].size() * 0.9)], apart[k].size()])
	print("same end in %d of %d" % [same, count])


func _command(job: Dictionary) -> String:
	var at := _v(job.at)
	var out := "--map=%s --at=%s,%s,%s --dir=%d --speed=%d" % [_set["map"], at[0], at[1], at[2], job.dir, int(job.speed)]
	if job.has("velocity"):
		var v := _v(job.velocity)
		out += " --velocity=%s,%s,%s" % [v[0], v[1], v[2]]
	return out


func _replay() -> int:
	_real = true
	var read: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(_set["replay"])))
	var shard := String(_set.get("shard", "0/1")).split("/")
	var rows := []
	var groups: Array = read["groups"]
	for i in mini(groups.size(), int(_set.get("top", "60"))):
		var g: Dictionary = groups[i]
		if i % int(shard[1]) != int(shard[0]) or (_set.has("only") and g["id"] not in String(_set["only"]).split(",")):
			continue
		var row := {"group": g["id"], "tried": 0, "shown": false}
		# First the rides from the grid, then from close by with the speed the ball had there.
		var jobs := []
		for m in g["rides"]:
			jobs.append({"at": _vec(m["start"]), "normal": _vec(m["normal"]), "dir": int(m["dir"]), "speed": float(m["speed"])})
		for m in g["rides"]:
			if m.has("near"):
				jobs.append({"at": _vec(m["near"][0]), "dir": int(m["dir"]), "speed": 0.0, "velocity": _vec(m["near"][1])})
		await _enter()
		for job in jobs:
			_finds.clear()
			if not _in_park():
				await _enter()
			await _ride_real(job)
			row["tried"] += 1
			row["ends"] = row.get("ends", []) + [job["how"]]
			var hit := _finds.filter(func(f): return _vec(f["at"]).distance_to(_vec(g["at"])) <= GROUP_M * 1.5)
			if hit.is_empty():
				continue
			row["shown"] = true
			row["find"] = hit[0]
			row["command"] = _command(job)
			break
		print("stuck_search: group %s: %s at %s, %d rides tried, %.0f s, %s" % [g["id"], "the real ball shows it" if row["shown"] else "NOT with the real ball",
			g["at"], row["tried"], _wall_s(), row.get("command", "")])
		rows.append(row)
		var f := FileAccess.open(String(_set["out"]), FileAccess.WRITE)
		f.store_string(JSON.stringify({"map": _set["map"], "rows": rows}))
		f.close()
	return 0


# --- places of an older report ------------------------------------------------------------------------------------------

# Where a ball rests over the ground at this start, and why the start had to move: "" when it stays as it was.
func _seat_of(at: Vector3) -> Array:
	var ball := SphereShape3D.new()
	# A start in the middle of a ride may touch the ground.
	ball.radius = Tuning.RADIUS - 0.05
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = WORLD
	q.exclude = [_game.player.body().get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, at)
	var why := ""
	var ground := _bed(at.x, at.z)
	var in_ground := _space.intersect_shape(q, 8).filter(func(h): return h.collider.name == &"TileAll")
	var under := _ray(at, at + Vector3.DOWN * 600.0)
	if not in_ground.is_empty() or at.y < ground:
		why = "lay in the ground"
	elif under.is_empty() or at.y - Tuning.RADIUS - under.position.y > 1.0:
		why = "hung over the ground"
		if not under.is_empty():
			ground = under.position.y
	if why == "":
		return [at, ""]
	return [Vector3(at.x, ground + 1.05, at.z), "%s, ground %.2f" % [why, ground]]


# One ride. Says how it ended, all that it found, and how near it came to the place.
func _ride_again(job: Dictionary, was: Vector3) -> Dictionary:
	await _enter()
	_finds.clear()
	var r := Rider.new()
	r.ball = _game.player.body()
	r.state = _game.player.state
	var seat := _seat_of(job.at)
	job["at"] = seat[0]
	_seat(r, job)
	var nearest := INF
	var speeds := PackedFloat32Array()
	while r.live:
		await physics_frame
		var count := _finds.size()
		_step(r)
		var at := r.ball.global_position
		nearest = minf(nearest, at.distance_to(was))
		if not r.escaping:
			speeds.append(r.ball.linear_velocity.length())
		for f in _finds.slice(count):
			if not f.has("speeds"):
				# A stop is called after 3 s of standing, or 6 s in one spot: the speed in the 2 s before that.
				var end := maxi(0, speeds.size() - int((SLOW_S if r.why == "stopped" else PEN_S) * _hz))
				var fastest := 0.0
				for v in speeds.slice(maxi(0, end - 2 * _hz), end + 1):
					fastest = maxf(fastest, v)
				f["speeds"] = [snappedf(fastest, 0.1), snappedf(speeds[-1], 0.1)]
	if r.job["how"] == "trapped":
		_finds[-1]["jump_frees"] = await _jump_out(r)
	_source.hold = {}
	return {"command": _command(job), "moved_start": seat[1], "how": r.job["how"], "nearest_m": snappedf(nearest, 0.1), "finds": _finds.duplicate(true)}


func _again() -> void:
	_real = true
	var shard := String(_set.get("shard", "0/1")).split("/")
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string(String(_set["places"])))
	var rows := []
	for i in places.size():
		var p: Dictionary = places[i]
		if i % int(shard[1]) != int(shard[0]) or (_set.has("only") and p["id"] not in String(_set["only"]).split(",")):
			continue
		var was := _vec(p["was"])
		var velocity := _vec(p["velocity"]) if p.has("velocity") else Vector3.ZERO
		var ahead := velocity if p.has("velocity") else way_of(int(p["dir"]))
		var side := Vector3(ahead.x, 0.0, ahead.z).normalized().cross(Vector3.UP)
		var row := {"id": p["id"], "was": p["was"], "rides": []}
		for shift: float in [0.0, -1.0, 1.0]:
			var at := _vec(p["at"])
			if shift != 0.0:
				# As high over the ground as the first ride of this place started.
				var first := _vec(row["rides"][0]["at"])
				at = first + side * shift
				at.y += _bed(at.x, at.z) - _bed(first.x, first.z)
			var job := {"at": at, "dir": int(p["dir"]), "speed": float(p["speed"])}
			if p.has("velocity"):
				job["velocity"] = velocity
			var ride: Dictionary = await _ride_again(job, was)
			ride["shift_m"] = shift
			ride["at"] = _v(job["at"])
			row["rides"].append(ride)
			var here: Array = ride["finds"].filter(func(f): return _vec(f["at"]).distance_to(was) <= GROUP_M * 1.5)
			print("stuck_search: place %s shift %+.0f: %s, came within %.1f m, %s, %s%s" % [p["id"], shift, "STILL THERE" if not here.is_empty() else "no find here",
				ride["nearest_m"], ride["how"], ride["command"], "" if ride["moved_start"] == "" else " (start %s)" % ride["moved_start"]])
			for f in ride["finds"]:
				print("find: %s" % JSON.stringify(f))
			if not here.is_empty():
				row["find"] = here[0]
				break
		rows.append(row)
		var f := FileAccess.open(String(_set["out"]), FileAccess.WRITE)
		f.store_string(JSON.stringify(rows, " "))
		f.close()


# --- what is drawn against what is solid -------------------------------------------------------------------------------

const LOOK_M := 3.0
const LOOK_STEP_M := 0.5


func _solid_ground(x: float, z: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 700.0, z), Vector3(x, -700.0, z), WORLD)
	q.hit_back_faces = false
	var skip: Array[RID] = [_game.player.body().get_rid()]
	for i in 40:
		q.exclude = skip
		var hit := _space.intersect_ray(q)
		if hit.is_empty() or hit.collider.name == &"TileAll":
			return hit
		skip.append(hit.rid)
	return {}


# The drawn ground at its finest. It draws 1 m cells and halves them one way or the other, so in the middle of a cell
# there are two heights. [] where its shader leaves it out because rock is drawn there instead.
func _drawn_ground(x: float, z: float, bare: Image, lined: Image) -> Array:
	for cover: Image in [bare, lined]:
		if cover != null and _pixel(cover, x, z) * 255.0 > (220.0 if cover == bare else 229.0):
			return []
	var data: Object = _terrain_node().terrain3d.data
	var x0 := floorf(x)
	var z0 := floorf(z)
	var u := x - x0
	var v := z - z0
	var a: float = data.get_height(Vector3(x0, 0.0, z0))
	var b: float = data.get_height(Vector3(x0 + 1.0, 0.0, z0))
	var c: float = data.get_height(Vector3(x0, 0.0, z0 + 1.0))
	var d: float = data.get_height(Vector3(x0 + 1.0, 0.0, z0 + 1.0))
	var one := a + (b - a) * u + (c - a) * v if u + v <= 1.0 else d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
	var other := a + (b - a) * u + (d - b) * v if u >= v else a + (c - a) * v + (d - c) * u
	return [one, other]


# As the shader reads it: one point every 2 m, smooth between them.
static func _pixel(image: Image, x: float, z: float) -> float:
	var at := (Vector2(x, z) + Vector2.ONE * 800.0) * 0.5
	var i := Vector2i(at.floor())
	var share := at - Vector2(i)
	var last := image.get_width() - 1
	var get_at := func(dx: int, dz: int) -> float: return image.get_pixel(clampi(i.x + dx, 0, last), clampi(i.y + dz, 0, last)).r
	return lerpf(lerpf(get_at.call(0, 0), get_at.call(1, 0), share.x), lerpf(get_at.call(0, 1), get_at.call(1, 1), share.x), share.y)


func _terrain_node() -> Node3D:
	return _terrain.geometry_root(_stage).find_child("Ground", true, false)


# Where the pieces of a MultiMesh stand. A headless engine keeps no such numbers, except where the game noted them.
static func _stands_of(view: MultiMeshInstance3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var many := view.multimesh
	var numbers := many.buffer
	if numbers.is_empty() and view.has_meta("instance_buffer"):
		numbers = view.get_meta("instance_buffer")
	if many.instance_count <= 0 or numbers.size() < many.instance_count * 12:
		return out
	var wide := numbers.size() / many.instance_count
	for i in many.instance_count if many.visible_instance_count < 0 else mini(many.visible_instance_count, many.instance_count):
		var n := numbers.slice(i * wide, i * wide + 12)
		out.append(view.global_transform * Transform3D(Vector3(n[0], n[4], n[8]), Vector3(n[1], n[5], n[9]), Vector3(n[2], n[6], n[10]), Vector3(n[3], n[7], n[11])))
	return out


# The heights of every drawn piece at each point: [{Vector2: [[height, what, looks up]]}, MultiMeshes unread]
func _drawn_pieces(centre: Vector3, points: Array) -> Array:
	var out := {}
	for p: Vector2 in points:
		out[p] = []
	var reach := Rect2(centre.x, centre.z, 0.0, 0.0).grow(LOOK_M)
	var unread := {}
	for view: GeometryInstance3D in _game.find_children("*", "GeometryInstance3D", true, false):
		if not view.is_visible_in_tree() or view.layers == 0 or view.visibility_range_begin > 10.0 or _game.player.body().is_ancestor_of(view) \
				or view.get_world_3d() != _game.get_world_3d():
			continue
		var mesh: Mesh = null
		var stands: Array[Transform3D] = []
		if view is MeshInstance3D:
			mesh = view.mesh
			stands = [view.global_transform]
		elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
			mesh = view.multimesh.mesh
			stands = _stands_of(view)
			if stands.is_empty() and view.multimesh.instance_count > 0:
				unread[_name_of(view)] = true
		if mesh == null:
			continue
		var faces := PackedVector3Array()
		var what := _name_of(view)
		for stand in stands:
			var box: AABB = stand * mesh.get_aabb()
			if not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(reach, true) \
					or box.end.y < centre.y - 12.0 or box.position.y > centre.y + 12.0:
				continue
			if faces.is_empty():
				faces = mesh.get_faces()
			for i in range(0, faces.size() - 2, 3):
				var a := stand * faces[i]
				var b := stand * faces[i + 1]
				var c := stand * faces[i + 2]
				var flat := Rect2(a.x, a.z, 0.0, 0.0).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))
				if not flat.intersects(reach, true):
					continue
				# Godot winds its faces clockwise.
				var up := (c - a).cross(b - a).y
				if absf(up) < 1e-7:
					continue
				for p: Vector2 in points:
					if not flat.grow(0.001).has_point(p):
						continue
					var share := Geometry3D.get_triangle_barycentric_coords(Vector3(p.x, 0.0, p.y), Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), Vector3(c.x, 0.0, c.z))
					if minf(share.x, minf(share.y, share.z)) >= -0.0005:
						out[p].append([a.y * share.x + b.y * share.y + c.y * share.z, what, up > 0.0])
	return [out, unread.keys()]


func _against_the_drawing() -> void:
	if not await Drawn.whole(_game, _stage):
		printerr("stuck_search: the park was not whole")
	var bare_file := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % _set["map"], FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var bare := Image.create_from_data(ParkTerrain.SIDE, ParkTerrain.SIDE, false, Image.FORMAT_R8, bare_file.get_buffer(ParkTerrain.SIDE * ParkTerrain.SIDE))
	var lining: Texture2D = ParkTerrain.CliffSkin.linings(String(_set["map"]))
	var lined: Image = lining.get_image() if lining != null else null
	var rows := []
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(String(_set["drawn"]))):
		if not row.has("find"):
			continue
		var centre := _vec(row["find"]["at"])
		var points := []
		var steps := int(LOOK_M / LOOK_STEP_M)
		for i in range(-steps, steps + 1):
			for j in range(-steps, steps + 1):
				var p := (Vector2(centre.x, centre.z) / LOOK_STEP_M).round() * LOOK_STEP_M + Vector2(i, j) * LOOK_STEP_M
				if p.distance_to(Vector2(centre.x, centre.z)) <= LOOK_M:
					points.append(p)
		for c in row["find"]["contacts"]:
			points.append(Vector2(c["p"][0], c["p"][2]))
		var pieces := _drawn_pieces(centre, points)
		var table := []
		for p: Vector2 in points:
			var hit := _solid_ground(p.x, p.y)
			if hit.is_empty():
				continue
			var drawn: Array = pieces[0][p]
			for y in _drawn_ground(p.x, p.y, bare, lined):
				drawn.append([y, "Terrain3D", true])
			table.append({"x": p.x, "z": p.y, "solid": snappedf(hit.position.y, 0.001), "slope": snappedf(rad_to_deg(acos(clampf(hit.normal.y, -1.0, 1.0))), 0.1),
				"drawn": drawn.map(func(d): return [snappedf(d[0], 0.001), d[1], d[2]])})
		rows.append({"id": row["id"], "at": row["find"]["at"], "points": table, "contacts": row["find"]["contacts"].size(), "unread": pieces[1]})
		print("stuck_search: %s at %s, %d points, %d MultiMeshes unread" % [row["id"], centre, table.size(), pieces[1].size()])
	var f := FileAccess.open(String(_set["out"]), FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()


# --- groups -----------------------------------------------------------------------------------------------------------

func _merge(files: PackedStringArray, out_path: String) -> int:
	var finds := []
	var known := {}
	var tally := {}
	var reach := {}
	var rides := 0
	var of := 0
	var map_id := ""
	var starts := 0
	for path in files:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		map_id = d["map"]
		starts = int(d["starts"])
		rides += int(d["next"]) - int(d["from"])
		of = maxi(of, int(d["of"]) * int(String(d["shard"]).get_slice("/", 1)))
		for f in d["finds"]:
			# A search that was carried on rides some starts a second time.
			var key := "%d %d %d %s %.0f" % [f["start_id"], f["dir"], f["speed"], f["kind"], f["t"]]
			if not known.has(key):
				known[key] = true
				finds.append(f)
		for k in d["tally"]:
			tally[k] = int(tally.get(k, 0)) + int(d["tally"][k])
		for k in d["reach"]:
			reach[k] = maxf(float(reach.get(k, 0.0)), float(d["reach"][k]))
	# A steep face beside the ball explains a loss that no contact ahead of it did, and a slow ball that turns round on a
	# slope loses that much by itself.
	var plain := finds.filter(func(f): return f["kind"] == "speed lost, nothing there" \
			and (float(f["speeds"][0]) < TURNS_MPS or f["contacts"].any(func(c): return float(c["n"][1]) < 0.9)))
	finds = finds.filter(func(f): return f not in plain)
	tally["loss at a wall or slope"] = int(tally.get("loss at a wall or slope", 0)) + plain.size()
	var groups := group(finds)
	var map = load("res://src/world/park/park_map.gd").new("res://src/world/park/%s.json" % map_id)
	for g in groups:
		var at := _vec(g["at"])
		g["line_m"] = 999
		for m in [8, 15, 30, 60, 120]:
			if map.line_within(Vector2(at.x, at.z), float(m)):
				g["line_m"] = m
				break
		# How likely a player meets it: the rides that came from further off, more so beside a drawn way.
		g["score"] = snappedf((g["came"] + 0.2 * (g["count"] - g["came"])) * {8: 1.0, 15: 0.9, 30: 0.7, 60: 0.5, 120: 0.35, 999: 0.25}[g["line_m"]], 0.01)
	groups.sort_custom(func(a, b): return a["score"] > b["score"] if a["score"] != b["score"] else a["id"] < b["id"])
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"map": map_id, "starts": starts, "rides": rides, "of": of, "tally": tally, "groups": groups, "reach": reach}, " "))
	f.close()
	print("stuck_search: %s, %d of %d rides from %d starts, %d finds in %d groups\n%s" % [map_id, rides, of, starts, finds.size(), groups.size(), tally])
	for i in mini(groups.size(), int(_set.get("top", "40"))):
		var g: Dictionary = groups[i]
		print("%3d %-5s %7.1f  %-26s rides %d (%d from afar), way %s m, %s, %s" % [i + 1, g["id"], g["score"], str(g["at"]), g["count"], g["came"], g["line_m"], g["kinds"], g["who"]])
	if _set.has("starts"):
		_basins(reach, String(_set["starts"]))
	return 0


# Starts from which no ride at all got far: hollows too wide for the 5 m rule.
func _basins(reach: Dictionary, starts_path: String) -> void:
	var found := 0
	for line in FileAccess.get_file_as_string(starts_path).split("\n", false).slice(1):
		var cell := line.split("\t")
		if reach.has(cell[0]) and float(reach[cell[0]]) < BASIN_M:
			found += 1
			print("no ride got %.0f m away: start %s at %s, %s, %s on %s, furthest %.1f m" % [BASIN_M, cell[0], cell[1], cell[3], cell[2], cell[7], reach[cell[0]]])
	print("stuck_search: %d starts of %d that no ride left" % [found, reach.size()])


# The find with the most others within 6 m becomes a group with them, then the next one.
static func group(finds: Array) -> Array:
	var cells := {}
	for i in finds.size():
		var c := _cell(_vec(finds[i]["at"]))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(i)
	var near := []
	for i in finds.size():
		var mine := _vec(finds[i]["at"])
		var list := []
		var c := _cell(mine)
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					for j in cells.get(c + Vector3i(x, y, z), []):
						if mine.distance_to(_vec(finds[j]["at"])) <= GROUP_M:
							list.append(j)
		near.append(list)
	var order := range(finds.size())
	order.sort_custom(func(a, b): return near[a].size() > near[b].size() if near[a].size() != near[b].size() else a < b)
	var taken := {}
	var out := []
	for i in order:
		if taken.has(i):
			continue
		var members: Array = near[i].filter(func(j): return not taken.has(j))
		var kinds := {}
		var who := {}
		var came := 0
		for j in members:
			taken[j] = true
			var f: Dictionary = finds[j]
			kinds[f["kind"]] = int(kinds.get(f["kind"], 0)) + 1
			if _vec(f["start"]).distance_to(_vec(f["at"])) > 20.0:
				came += 1
			var names := {}
			for c in f["contacts"]:
				names["%s (%s)" % [c["who"], c["file"]]] = true
			for n in names:
				who[n] = int(who.get(n, 0)) + 1
		var worst: Array = members.duplicate()
		worst.sort_custom(func(a, b): return _rank(finds[a]) < _rank(finds[b]) if _rank(finds[a]) != _rank(finds[b]) else a < b)
		out.append({"id": "g%d" % (out.size() + 1), "at": finds[i]["at"], "count": members.size(), "came": came, "kinds": kinds, "who": who,
			"rides": worst.slice(0, 4).map(func(j): return finds[j])})
	return out


static func _rank(f: Dictionary) -> float:
	return (0.0 if f["kind"] == "trapped" else 1000.0) + float(f["t"])


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i((p / GROUP_M).floor())


# --- the proof --------------------------------------------------------------------------------------------------------

# A flat place with room round it.
func _flat_place(starts: Array) -> Vector3:
	for s in starts:
		if s.slope > 4.0 or absf(s.over) > 0.2:
			continue
		var clear := true
		for d in 16:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * d / 16.0)
			for m in [6.0, 14.0, 24.0]:
				if absf(_terrain.floor_height(s.at.x + way.x * m, s.at.z + way.z * m) - s.ground) > 0.12 * m:
					clear = false
			clear = clear and _ray(s.at, s.at + way * 26.0 + Vector3.UP * 3.5).is_empty()
		if clear:
			return s.at
	return Vector3.INF


# Moves the loaded ground within `half` metres of a place down by `depth`, or takes it out.
func _dig(at: Vector3, half: float, depth: float) -> int:
	var moved := 0
	for holder: CollisionShape3D in _game.find_children("*", "CollisionShape3D", true, false):
		var floor_shape := holder.shape as HeightMapShape3D
		if floor_shape == null:
			continue
		var data := floor_shape.map_data
		var before := moved
		for j in floor_shape.map_depth:
			for i in floor_shape.map_width:
				var p := holder.global_transform * Vector3(i - (floor_shape.map_width - 1) * 0.5, 0.0, j - (floor_shape.map_depth - 1) * 0.5)
				if absf(p.x - at.x) <= half and absf(p.z - at.z) <= half:
					data[j * floor_shape.map_width + i] = NAN if depth == INF else data[j * floor_shape.map_width + i] - depth
					moved += 1
		if moved > before:
			floor_shape.map_data = data
	return moved


func _prove() -> int:
	var place := _flat_place(_starts(GRID_M))
	if place == Vector3.INF:
		printerr("stuck_search: no flat place for the proof")
		return 2
	print("stuck_search: the proof stands at %s" % place)
	var bad := 0
	var lip: StaticBody3D = null
	for plant in ["none", "lip", "pit", "hole"]:
		if lip != null:
			lip.free()
			lip = null
		match plant:
			"lip":
				lip = StaticBody3D.new()
				lip.name = "PlantedLip"
				var holder := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(1.0, 0.8, 20.0)
				holder.shape = box
				lip.add_child(holder)
				lip.position = place + Vector3.DOWN * Tuning.RADIUS
				_game.add_child(lip)
			"pit":
				_dig(place, 3.0, 5.0)
			"hole":
				_dig(place, 3.0, INF)
		for i in 5:
			await physics_frame
		_finds.clear()
		_tally.clear()
		_jobs = []
		_next = 0
		for d in DIRS:
			for speed: float in SPEEDS:
				_jobs.append({"at": place - way_of(d) * 12.0 + Vector3.UP, "dir": d, "speed": speed})
		await _search(24, 0.0)
		var here := _finds.filter(func(f): return Vector2(f["at"][0] - place.x, f["at"][2] - place.z).length() < 9.0)
		var kinds := {}
		for f in here:
			kinds[f["kind"]] = int(kinds.get(f["kind"], 0)) + 1
		var good := false
		match plant:
			"none": good = here.is_empty()
			"lip": good = here.any(func(f): return "lip" in f["kind"] and f["contacts"].any(func(c): return "PlantedLip" in c["who"]))
			"pit": good = kinds.has("trapped")
			"hole": good = kinds.has("below")
		bad += 0 if good else 1
		print("%s planted %s: %d of %d rides find it, %s" % ["PASS" if good else "FAIL", plant, here.size(), _jobs.size(), kinds])
	return 1 if bad > 0 else 0
