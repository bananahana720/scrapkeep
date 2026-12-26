extends SceneTree

# Records where a ball flies around the hanging island when only the sail key is held, and tells which of the fight's
# ropes it meets. No rope stands here: the paths go to a file, so that any placing of them can be judged by the same flights.
#   godot --headless --audio-driver Dummy --fixed-fps 90 --path sketches/core-loop --script res://tools/isle_rope_flights.gd \
#     -- --out=/abs/flights.json --count=20
# --only=kite,tram flies just those ways.
# With --steer the pilot answers the mark: once a rope is marked, they look at it and hold W with the sail.
# With --road in place of those two it rolls a ball over the road out instead, at both ends of where its crest may lie.
# With --edges it rolls badly aimed balls at the edges of that road and over the stones round the tip, W held.
# Real Jolt contacts, the real sail, drag and net, no enemies and no rescue.
const Terrain := preload("res://src/world/terrain.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Fight := preload("res://src/combat/warden_islands.gd")

const IsleRig := preload("res://src/world/park/isle_rig.gd")

const HZ := 90
const EVERY := 3
const POOL := 60
const SAMPLE_SEED := 412
const SPEEDS := [14.0, 20.0, 27.0]
const CENTRE := Vector3(0, 0, 520)
const HANG := 1.3
# The last cable of each way up, and the speed it carries at least.
const RIDES := {
	"tram": [Vector3(-67, 79, 45), Vector3(-46, 108, 193), 28.0],
	"kite": [Vector3(284, 68, 18), Vector3(200, 113, 130), 34.0],
	"roost": [Vector3(-285, 67, 115), Vector3(-165, 98, 330), 28.0],
	"east_wheel": [Vector3(227, 84, 580.8), Vector3(183.5, 92, 569.2), 30.0],
	# The west wheel forks: one branch to the first rope, one to the third.
	"west_to_1": [Vector3(-61.25, 84, 298), Vector3(-44, 92, 325), 30.0],
	"west_to_3": [Vector3(-155, 74, 345), Vector3(-134, 86, 384), 30.0]}
const LATE_MOST := 0.6
const REACT_S := 0.4
const SIDE_MOST := 3.0
const TURN_MOST := 5.0
const FLIGHT_S := 14.0
const NET_S := 22.0
const WAYS_OUT := {"S": Vector2(0, -1), "W and left": Vector2(-1, 1), "W and right": Vector2(1, 1)}

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var terrain
var tuning
var rng := RandomNumberGenerator.new()
var count := 20
var out := ""
var only := PackedStringArray()
var jobs: Array[Dictionary] = []
var done: Array[Dictionary] = []
var fight := Fight.new()
var steer := "--steer" in OS.get_cmdline_user_args()


func _initialize() -> void:
	rng.seed = SAMPLE_SEED
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
	Engine.physics_ticks_per_second = HZ
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	tuning = Tuning.new()
	terrain = Terrain.new(Park.new())
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain.build(world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	if "--road" in OS.get_cmdline_user_args():
		await _roads(world)
		quit()
		return
	if "--edges" in OS.get_cmdline_user_args():
		await _edges(world)
		quit()
		return
	_plan()
	if not only.is_empty():
		jobs = jobs.filter(func(job: Dictionary) -> bool: return job.way in only)
	var trials := []
	for i in mini(POOL, jobs.size()):
		var player := PlayerBall.new()
		var events := GameEvents.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(tuning, events, terrain.spawn_point(1))
		player.set_process(false)
		player.kit.open_sky = true
		trials.append(_start(player))
	while not trials.is_empty():
		await physics_frame
		for i in range(trials.size() - 1, -1, -1):
			if _over(trials[i]):
				done.append(trials[i].row)
				if jobs.is_empty():
					trials[i].player.set_frozen(true)
					trials.remove_at(i)
				else:
					trials[i] = _start(trials[i].player)
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"hz": HZ / EVERY, "flights": done}))
	file.close()
	_tell()
	print("FLIGHTS %d %s" % [done.size(), out])
	quit()


# Straight on with the key held and with none, from before the foot of the road to the gates.
func _roads(world: Node3D) -> void:
	var player := PlayerBall.new()
	var events := GameEvents.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(tuning, events, terrain.spawn_point(1))
	player.set_process(false)
	var gates := CENTRE.z + IsleRig.GATES_AT
	for ahead: float in [IsleRig.Landing.ROAD_FROM.x, IsleRig.Landing.ROAD_FROM.y]:
		var crest := Vector3(0, 0, CENTRE.z + ahead)
		crest.y = terrain.height(0, crest.z) + IsleRig.ROAD_RISE_M
		var from := Vector3(0, 0, crest.z - IsleRig.Landing.ROAD_AHEAD_M)
		from.y = terrain.height(0, from.z) + Tuning.RADIUS * 1.05
		var road := IsleRig.build_road(crest, crest + Vector3(IsleRig.ASIDE_M, -IsleRig.ROAD_RISE_M, 0.0), terrain, IsleRig.GATES_AT - ahead)
		world.add_child(road)
		for speed: float in [16.0, 20.0, 27.0]:
			for held in [false, true]:
				player.source.hold = {"move": Vector2(0, 1)} if held else {}
				player.reset_to(from, Vector3.BACK * speed)
				player.drive_basis = Basis.looking_at(Vector3.BACK)
				var top := -INF
				var slowest := INF
				var air := 0
				var longest := 0
				var clear := 0.0
				var hardest := 0.0
				var was: Vector3 = player.state.velocity
				var p := from
				var ticks := 0
				while p.z < gates and ticks < HZ * 12:
					await physics_frame
					ticks += 1
					p = player.shown_position()
					var v: Vector3 = player.state.velocity
					top = maxf(top, p.y)
					slowest = minf(slowest, v.z)
					hardest = maxf(hardest, (v - was).length())
					was = v
					air = 0 if player.state.on_floor() else air + 1
					longest = maxi(longest, air)
					clear = maxf(clear, p.y - Tuning.RADIUS - maxf(terrain.height(p.x, p.z), _deck_under(p, crest)))
				print("ROAD crest=%.0f speed=%.0f key=%s out=%s after=%.1fs top=%.1f over crest=%.1f slowest=%.1f in the air=%.2fs clear=%.1fm hardest jolt=%.1f at the gates y=%.1f ground=%.1f x=%.1f v=%s" % [
					crest.z, speed, held, p.z >= gates, float(ticks) / HZ, top, top - crest.y, slowest, float(longest) / HZ, clear, hardest, p.y,
					terrain.height(p.x, p.z), p.x, player.state.velocity.snappedf(0.1)])
		road.free()
		await physics_frame


# Straight and slanted, on both sides, with the tip standing at either side. A ball that stands still is told with its place.
func _edges(world: Node3D) -> void:
	const START_M := 46.0
	const RUN_S := 10.0
	var lines: Array[Dictionary] = []
	for speed: float in [8.0, 15.0, 25.0]:
		for turn: float in [-20.0, 0.0, 20.0]:
			for edge: float in [-IsleRig.ROAD_EDGE_M, IsleRig.ROAD_EDGE_M]:
				lines.append({"what": "edge", "aim": edge, "turn": turn, "speed": speed})
			for beside: float in [-5.0, 0.0, 5.0]:
				lines.append({"what": "stones", "aim": beside, "turn": turn, "speed": speed})
	for line in lines:
		var player := PlayerBall.new()
		var events := GameEvents.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(tuning, events, terrain.spawn_point(1))
		player.set_process(false)
		player.source.hold = {"move": Vector2(0, 1)}
		line.player = player
	for ahead: float in [IsleRig.Landing.ROAD_FROM.x, IsleRig.Landing.ROAD_FROM.y]:
		for side: float in [-1.0, 1.0]:
			var crest := Vector3(0, 0, CENTRE.z + ahead)
			crest.y = terrain.height(0, crest.z) + IsleRig.ROAD_RISE_M
			var foot := Vector3(IsleRig.ASIDE_M * side, 0, crest.z)
			foot.y = terrain.height(foot.x, foot.z)
			var road := IsleRig.build_road(crest, foot, terrain, IsleRig.GATES_AT - ahead)
			world.add_child(road)
			var tip := _tip(foot + Vector3.DOWN * IsleRig.STUCK_M)
			world.add_child(tip)
			for line in lines:
				var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(line.turn))
				var aim: Vector3 = Vector3(line.aim, 0, crest.z) if line.what == "edge" else foot + Vector3.RIGHT * line.aim
				var from: Vector3 = aim - way * START_M
				from.y = terrain.height(from.x, from.z) + Tuning.RADIUS * 1.05
				line.player.drive_basis = Basis.looking_at(way)
				line.player.reset_to(from, way * line.speed)
				line.merge({"slowest": INF, "slow_at": from, "still": 0, "longest": 0, "nearest": INF}, true)
			for tick in roundi(HZ * RUN_S):
				await physics_frame
				for line in lines:
					var p: Vector3 = line.player.shown_position()
					# Only what happens on the road and the stones counts, not the bowl's rim behind them.
					if tick < 2 or p.z > CENTRE.z + IsleRig.GATES_AT:
						continue
					var pace: float = line.player.state.velocity.length()
					line.nearest = minf(line.nearest, (p - foot).slide(Vector3.UP).length())
					line.still = line.still + 1 if pace < 1.0 else 0
					line.longest = maxi(line.longest, line.still)
					if pace < line.slowest:
						line.slowest = pace
						line.slow_at = p
			for line in lines:
				print("EDGE crest=%.0f tip=%+.0f %s aim=%+.0f turn=%+.0f speed=%.0f slowest=%.1f at=%s stood=%.2fs nearest to the tip=%.1f end=%s v=%.1f" % [
					crest.z, foot.x, line.what, line.aim, line.turn, line.speed, line.slowest, line.slow_at.snappedf(0.1), float(line.longest) / HZ,
					line.nearest, line.player.shown_position().snappedf(0.1), line.player.state.velocity.length()])
			await _free_them(lines, foot)
			road.free()
			tip.free()
			await physics_frame


# Every ball that still stands after its run tries each way out from there: back, left and right. It is free 4 m on.
func _free_them(lines: Array[Dictionary], foot: Vector3) -> void:
	var stuck := lines.filter(func(line: Dictionary) -> bool: return line.still > 0)
	for line in stuck:
		line.place = line.player.shown_position()
		line.freed = {}
	for way: String in WAYS_OUT:
		for line in stuck:
			line.player.reset_to(line.place, Vector3.ZERO)
			line.player.source.hold = {"move": WAYS_OUT[way]}
		for tick in HZ * 3:
			await physics_frame
			for line in stuck:
				if not line.freed.has(way) and line.player.shown_position().distance_to(line.place) > 4.0:
					line.freed[way] = snappedf(float(tick) / HZ, 0.1)
	for line in stuck:
		print("STANDS tip=%+.0f crest=%.0f %s aim=%+.0f turn=%+.0f speed=%.0f at=%s free after seconds %s%s" % [foot.x, foot.z, line.what, line.aim,
			line.turn, line.speed, line.place.snappedf(0.1), line.freed, "" if line.freed.size() == WAYS_OUT.size() else " NOT BY EVERY KEY"])
		line.player.source.hold = {"move": Vector2(0, 1)}
	print("STANDING %d of %d" % [stuck.size(), lines.size()])


# The cone of the tip's collision model.
static func _tip(at: Vector3) -> StaticBody3D:
	var cone := PackedVector3Array([Vector3.ZERO])
	for k in 12:
		cone.append(Vector3(0, 49, 20.8).rotated(Vector3.UP, TAU * k / 12))
	var shape := CollisionShape3D.new()
	shape.shape = ConvexPolygonShape3D.new()
	shape.shape.points = cone
	var body := StaticBody3D.new()
	body.add_child(shape)
	body.position = at
	return body


# The road's surface under the ball, by a ray, because the terrain does not know of it.
func _deck_under(p: Vector3, crest: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p, Vector3(p.x, crest.y - 20.0, p.z), 1)
	ray.hit_back_faces = true
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if not hit.is_empty() and hit.collider is StaticBody3D else -INF


func _tell() -> void:
	var rows := {}
	for row in done:
		var key := "%s %d" % [row.way, row.speed]
		if not rows.has(key):
			rows[key] = {"of": 0, "called": 0, "misled": 0, "hit": 0, "ropes": [0, 0, 0], "late": []}
		var tally: Dictionary = rows[key]
		tally.of += 1
		tally.called += int(row.called >= 0)
		tally.misled += int(row.called >= 0 and row.rope < 0)
		if row.rope >= 0:
			tally.hit += 1
			tally.ropes[row.rope] += 1
			tally.late.append(row.met_s)
	for key: String in rows:
		var tally: Dictionary = rows[key]
		tally.late.sort()
		print("ROPE %-18s hit %3d of %3d  ropes 1/2/3 = %s  marked %d, marked and missed %d  after %s s" % [key, tally.hit, tally.of, tally.ropes, tally.called, tally.misled,
			"%.1f to %.1f" % [tally.late[0], tally.late[-1]] if tally.late else "-"])


func _plan() -> void:
	for key: String in RIDES:
		var row: Array = RIDES[key]
		var cable: Vector3 = row[1] - row[0]
		var flat := cable.slide(Vector3.UP)
		for speed: float in SPEEDS + [row[2]]:
			for i in count:
				var way := flat.normalized().rotated(Vector3.UP, deg_to_rad(rng.randf_range(-TURN_MOST, TURN_MOST)))
				var at: Vector3 = row[1] + Vector3.DOWN * HANG + flat.normalized().cross(Vector3.UP) * rng.randf_range(-SIDE_MOST, SIDE_MOST)
				jobs.append({"way": key, "speed": speed, "at": at, "v": way * speed + Vector3.UP * speed * cable.y / flat.length(),
					"look": way, "press": rng.randf_range(0.0, LATE_MOST), "net": false})
	# Off the last deck: two jumps at its lip, the second one held.
	for speed: float in SPEEDS:
		for i in count:
			var x := rng.randf_range(-20.0, 20.0)
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(rng.randf_range(-TURN_MOST, TURN_MOST)))
			var at := Vector3(x, 0.0, 170.0)
			at.y = terrain.height(at.x, at.z) + Tuning.RADIUS * 1.5
			jobs.append({"way": "lip", "speed": speed, "at": at, "v": way * speed + Vector3.UP * tuning.f("jump_speed"),
				"look": way, "press": 0.5 + rng.randf_range(0.0, LATE_MOST), "net": false})
	# Over the bowl's rim on any side, down into the net and back up. The pilot looks where the ball flies, or never turns.
	for turned in [true, false]:
		for speed: float in SPEEDS:
			for i in count * 2:
				var way := Vector3.BACK.rotated(Vector3.UP, TAU * (i + rng.randf()) / (count * 2))
				var at := CENTRE + way * 185.0
				at.y = terrain.height(at.x, at.z) + Tuning.RADIUS * 1.05
				jobs.append({"way": "net_turned" if turned else "net_straight", "speed": speed, "at": at, "v": way * speed,
					"look": way, "press": INF, "net": true, "turned": turned})


func _start(player: PlayerBall) -> Dictionary:
	var job: Dictionary = jobs.pop_front()
	player.source.hold = {}
	player.source.press = {}
	player.reset_to(job.at, job.v)
	player.drive_basis = Basis.looking_at(job.look)
	return {"player": player, "job": job, "fight": Fight.new(), "ticks": 0, "thrown": -1, "down": 0,
		"net": CatchNet.made_for(terrain.map(), tuning.f("gravity"), terrain.heights, tuning.f("cruise")),
		"row": {"way": job.way, "speed": job.speed, "path": [], "thrown": -1, "rope": -1, "met_s": 0.0, "called": -1}, "marked_s": 0.0}


func _over(trial: Dictionary) -> bool:
	var player: PlayerBall = trial.player
	var job: Dictionary = trial.job
	var p := player.shown_position()
	var v: Vector3 = player.state.velocity
	var now := float(trial.ticks) / HZ
	if trial.ticks % EVERY == 0:
		trial.row.path.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), int(player.kit.gliding), int(player.state.grounded)])
	if trial.row.rope < 0 and (not job.net or trial.thrown >= 0):
		trial.row.rope = fight.rope_at(terrain, p)
		trial.row.met_s = snappedf(now, 0.01)
		# Would the fight's mark send this flight to a rope?
		var marked: int = trial.fight.rope_called(p, v)
		trial.row.called = maxi(trial.row.called, marked)
		trial.marked_s = trial.marked_s + 1.0 / HZ if marked >= 0 else 0.0
		# Not before the sail is up: a key that is already held would keep it shut.
		if steer and trial.marked_s >= REACT_S and not player.source.hold.is_empty():
			player.drive_basis = Basis.looking_at((Fight.slice_at(marked, p.y) - p).slide(Vector3.UP).normalized())
			player.source.hold = {"jump_held": true, "move": Vector2(0, 1)}
	var push: Vector3 = trial.net.step(1.0 / HZ, p, v, -player.drive_basis.z, player.kit.gliding)
	if push != Vector3.ZERO:
		player.add_external_accel(push)
	if CatchNet.THROW in trial.net.facts:
		player.refresh_air()
		if trial.thrown < 0:
			trial.thrown = trial.ticks
			trial.row.thrown = trial.ticks / EVERY
	if job.net and job.turned and trial.thrown >= 0 and v.slide(Vector3.UP).length() > 4.0:
		player.drive_basis = Basis.looking_at(v.slide(Vector3.UP).normalized())
	# The key goes down at the top of the throw, or so long after the cable has ended.
	var due: bool = now >= job.press if not job.net else trial.thrown >= 0 and v.y < 2.0 and trial.ticks > trial.thrown + HZ / 2
	if due and player.source.hold.is_empty():
		player.source.press = {"jump_pressed": true}
		player.source.hold = {"jump_held": true}
	trial.ticks += 1
	trial.down = trial.down + 1 if player.state.on_floor() and (not job.net or trial.thrown >= 0) else 0
	return trial.down > HZ or now > (NET_S if job.net else FLIGHT_S) or not terrain.contains(p)
