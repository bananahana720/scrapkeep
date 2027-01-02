extends SceneTree

# Run headless with --fixed-fps matching -- --hz=60 (or 90, 120). Each clock replays
# the same seeded drops. Use real Jolt contacts and passive drag, no sail, enemies or
# Flow rescue. Stop at the first point where Flow would have to intervene.
# --park=park_crown flies another park. --rims lets every ball leave a deck's edge, rolling
# or with a jump, with the stick let go, held outward, held any way, or turned every second.
# --sides rolls every ball over the first deck's east or west edge with the park's scenery built, and says when one
# stands still out there or goes through timber that is only drawn. --trap adds a pocket under both edges that has to be
# found. --slow lets balls slower than 6 m/s leave every deck on every side, the stick let go, and tells the deck of both
# ends. --cases flies the falls a player reported. --unled lets a ball steer past its deck.
# Three plans tell the deck of both ends too, then how much of the gap from where the ball left to the landmark's deck lay
# behind it when it was caught, and how straight at that deck it left. They choose their own count: --ways rolls a ball off every deck, slow and
# fast, along the park's road and toward the landmark (off the landmark's deck on every side); --toward drops one all along
# the straight way from each deck to the landmark; --grid drops one everywhere that last rolled before the landmark.
# --every=5 flies only each fifth ball of such a plan, --from=1 begins with its second. --falls=2 lets the net know every deck and catch the ball twice
# before. --no-spared-deck is the net without its rule for the landmark's deck. --fight tells the net that the fight on the landmark's deck is running.
const Terrain := preload("res://src/world/terrain.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Flow := preload("res://src/core/flow.gd")
const Activities := preload("res://src/world/activities.gd")
const HighdraftScenery := preload("res://src/presentation/highdraft_scenery.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const LIMIT_S := 30
const EDGE_STEP_M := 2.0
const EDGE_LOOK_M := 400.0
# Start, speed and held way of falls that once took far too long.
const CASES := {"park_crown": [
	[Vector3(178, 134, 470), Vector3(14, 0, 0)], [Vector3(170, 134, 470), Vector3(45, 0, 0)],
	[Vector3(170, 134, 470), Vector3(14, 0, 0)], [Vector3(178, 134, 470), Vector3(45, 0, 0)],
	[Vector3(142, 60, -195), Vector3(30, 0, 0)], [Vector3(-142, 70, -240), Vector3(-14, 0, 0)]]}
const SAMPLE_SEED := 672649
const POOL := 64
const JUMP_MOST := 15.0
const TURNS_S := 1
const SLOWER_THAN := 6.0
const WAY_SPEEDS := [3.0, 14.0, 30.0, 50.0]
const WAY_PLACES := 4
const TOWARD_SPEEDS := [14.0, 30.0, 45.0]
const TOWARD_FALL := 30.0
const TOWARD_EVERY_M := 20.0
# --toward also flies a leap that a player once made off the last deck before the landmark's: where it fell, and how fast.
const LEAPT := {"park_crown": [Vector3(27.0, 0.0, 320.0), 30.0]}
const GRID_M := 40.0
const GRID_BEYOND_M := 60.0
# --sides: the speeds at the edge, how far along the deck from the start, and how far to the side a ball aims.
const SIDE_SPEEDS := [14.0, 20.0, 27.0]
const SIDE_ALONG_M := Vector2(8.0, 58.0)
const SIDE_TURN_RAD := 0.35
# A ball slower than this for so long has got stuck, unless it is back on the deck, this far from the edge.
const STILL_MPS := 0.5
const STILL_S := 3
const BACK_ON_M := 6.0

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

var terrain
var tuning
var rng := RandomNumberGenerator.new()
var hz := 90
var count := 2000
# Only balls that flew out over the gate.
var past_gate := false
var rims := false
var sides := false
var trap := false
# Only falls off the first lip, and each tells its throw: top, seconds in the air and distance.
var lip := false
# Name, triangles and place of each piece out there that has no body.
var drawn: Array[Array] = []
var cases := false
var slow := false
# The open ground above the net, grouped by the deck of the nearest landing place.
var grounds := {}
var unled := false
var ways := false
var toward := false
var grid := false
var falls := 0
var every := 1
var first := 0
var spares := true
var fight := false
var goal_deck := -1
# Where each ball last rolled, its start, way, speed and fall.
var plan: Array[Array] = []
var park := Park.new()
var graph
# Only these samples, each told tick by tick when the net changes what it does.
var only := PackedInt32Array()
var next := 0
var costs := PackedInt64Array()


func _initialize() -> void:
	rng.seed = SAMPLE_SEED
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			hz = int(arg.trim_prefix("--hz="))
		if arg.begins_with("--count="):
			count = int(arg.trim_prefix("--count="))
		past_gate = past_gate or arg == "--past-gate"
		trap = trap or arg == "--trap"
		sides = sides or trap or arg == "--sides"
		lip = lip or arg == "--lip"
		rims = rims or sides or lip or arg == "--rims"
		cases = cases or arg == "--cases"
		slow = slow or arg == "--slow"
		unled = unled or arg == "--unled"
		ways = ways or arg == "--ways"
		toward = toward or arg == "--toward"
		grid = grid or arg == "--grid"
		fight = fight or arg == "--fight"
		spares = spares and arg != "--no-spared-deck"
		if arg.begins_with("--falls="):
			falls = int(arg.trim_prefix("--falls="))
		if arg.begins_with("--every="):
			every = int(arg.trim_prefix("--every="))
		if arg.begins_with("--from="):
			first = int(arg.trim_prefix("--from="))
		if arg.begins_with("--park="):
			park.DEFS[0]["map"] = arg.trim_prefix("--park=")
		if arg.begins_with("--seed="):
			rng.seed = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--only="):
			for number in arg.trim_prefix("--only=").split(","):
				only.append(int(number))
			only.sort()
	Engine.physics_ticks_per_second = hz
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	tuning = Tuning.new()
	if cases:
		count = CASES[park.DEFS[0]["map"]].size()
	terrain = Terrain.new(park)
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	terrain.build(world)
	terrain.use(1)
	while not terrain.is_ready(1) or not terrain.rows_ready(1):
		await physics_frame
	terrain.finish_scatter(1)
	if sides:
		HighdraftScenery.build_park(terrain.geometry_root(1), terrain.map(), null, terrain.ground_callable(1))
		_find_drawn()
		if trap:
			_set_trap()
		await physics_frame
		var solids: Array = terrain.geometry_root(1).find_children("*Col*", "StaticBody3D", true, false).map(func(body): return String(body.name))
		print("SOLIDS ", solids, " DRAWN ", drawn.map(func(row): return row[0]))
	graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % park.DEFS[0]["map"])
	if slow:
		_find_grounds()
	goal_deck = terrain.map().landing_places().landmark_deck
	if not spares:
		terrain.map().landing_places().landmark_deck = -1
	if ways or toward or grid:
		_make_plan()
		plan.assign(range(first, plan.size(), every).map(func(i: int) -> Array: return plan[i]))
		count = plan.size()
		# The landmark's deck, how many balls, the middle arch and the way out through it.
		var arch: Vector2 = terrain.map().landing_places().gate
		print("PLAN ", JSON.stringify([goal_deck, count, arch.x, arch.y, arch.x - terrain.map().landmark.x, arch.y - terrain.map().landmark.z, terrain.map().landing_places().deck_before]))
	var trials := []
	for i in mini(only.size() if only else count, POOL):
		var player := PlayerBall.new()
		var events := GameEvents.new()
		world.add_child(events)
		world.add_child(player)
		player.source = Intent.Scripted.new()
		player.setup(tuning, events, terrain.spawn_point(1))
		player.set_process(false)
		player.kit.open_sky = bool(terrain.map().air().get("sail", false))
		trials.append(_drop(player))
	while not trials.is_empty():
		await physics_frame
		for i in range(trials.size() - 1, -1, -1):
			var trial: Dictionary = trials[i]
			if _done(trial):
				if next < (only[-1] if only else count):
					trials[i] = _drop(trial.player)
				else:
					trial.player.set_frozen(true)
					trials.remove_at(i)
	costs.sort()
	print("CATCH_US hz=%d n=%d median=%d p95=%d p99=%d max=%d over_ms=%d" % [
		hz, costs.size(), costs[costs.size() >> 1], costs[int(costs.size() * 0.95)],
		costs[int(costs.size() * 0.99)], costs[-1], costs.size() - costs.bsearch(1001)])
	quit()


func _drop(player: PlayerBall) -> Dictionary:
	var trial := _sample(player)
	while only and next not in only:
		trial = _sample(player)
	return trial


func _sample(player: PlayerBall) -> Dictionary:
	var rect: Rect2 = terrain.map().play_rect
	var start := Vector3.ZERO
	var net_y: float = terrain.map().sky_below()
	while true:
		start = Vector3(rng.randf_range(rect.position.x, rect.end.x), net_y - 0.1,
			rng.randf_range(rect.position.y, rect.end.y))
		if terrain.height(start.x, start.z) < net_y - Tuning.RADIUS:
			break
	var angle := rng.randf_range(0.0, TAU)
	var way := Vector3(sin(angle), 0.0, cos(angle))
	var speed := rng.randf_range(0.0, 60.0)
	var fall := rng.randf_range(0.0, 60.0)
	if past_gate:
		var gate: Vector2 = terrain.map().gate_slots[1]["at"]
		angle = rng.randf_range(-0.35, 0.35)
		way = Vector3(sin(angle), 0.0, cos(angle))
		speed = rng.randf_range(15.0, 45.0)
		fall = rng.randf_range(25.0, 40.0)
		start = Vector3(gate.x + rng.randf_range(-60.0, 60.0), net_y - 0.1, gate.y + rng.randf_range(70.0, 100.0))
	var held := Vector3.ZERO
	var turns: RandomNumberGenerator = null
	# Where it last rolled on a deck.
	var off := Vector3.INF
	if rims:
		var places: PackedVector3Array = terrain.map().landing_places().at
		off = _rim(places[rng.randi_range(0, places.size() - 1)], way)
		start = _over(off, way)
		speed = rng.randf_range(4.0, 60.0)
		fall = -maxf(0.0, rng.randf_range(-JUMP_MOST, JUMP_MOST))
		if sides:
			var spawn: Vector3 = terrain.spawn_point(1)
			angle = (PI * 0.5 if next % 2 == 0 else -PI * 0.5) + rng.randf_range(-SIDE_TURN_RAD, SIDE_TURN_RAD)
			way = Vector3(sin(angle), 0.0, cos(angle))
			off = _rim(spawn + Vector3.BACK * rng.randf_range(SIDE_ALONG_M.x, SIDE_ALONG_M.y), way)
			start = _over(off, way)
			speed = SIDE_SPEEDS[(next >> 1) % SIDE_SPEEDS.size()]
			fall = 0.0
		if lip:
			angle = rng.randf_range(-SIDE_TURN_RAD, SIDE_TURN_RAD)
			way = Vector3(sin(angle), 0.0, cos(angle))
			off = _rim(terrain.spawn_point(1), way)
			start = _over(off, way)
			speed = rng.randf_range(SIDE_SPEEDS[0], 45.0)
			fall = 0.0
		var stick := rng.randi_range(0, 3)
		held = [Vector3.ZERO, way, way.rotated(Vector3.UP, rng.randf_range(0.0, TAU)), way][stick]
		if stick == 3:
			turns = RandomNumberGenerator.new()
			turns.seed = rng.randi()
	if slow:
		var decks := grounds.keys()
		var here: Array = grounds[decks[next % decks.size()]]
		off = _rim(here[rng.randi_range(0, here.size() - 1)], way)
		start = _over(off, way)
		speed = rng.randf_range(0.5, SLOWER_THAN)
		fall = 0.0
	if cases:
		var row: Array = CASES[park.DEFS[0]["map"]][next]
		start = row[0]
		speed = row[1].length()
		way = row[1] / speed
		fall = 0.0
		held = way
	if plan:
		off = plan[next][0]
		start = plan[next][1]
		way = plan[next][2]
		speed = plan[next][3]
		fall = plan[next][4]
		angle = atan2(way.x, way.z)
	player.reset_to(start, way * speed + Vector3.DOWN * fall)
	player.source.hold = {"move": Vector2(0.0, 1.0)} if held != Vector3.ZERO else {}
	if held != Vector3.ZERO:
		player.drive_basis = Basis.looking_at(held)
	var net = CatchNet.made_for(terrain.map(), tuning.f("gravity"), terrain.heights, tuning.f("cruise"))
	if falls > 0:
		_fell_before(net, start)
	if off.is_finite():
		# The net has seen it roll here.
		net.step(1.0 / hz, off + Vector3.UP * Tuning.RADIUS, way * speed, way)
	next += 1
	return {"off": off, "player": player, "net": net, "way": way, "ticks": 0, "left": 0, "throws": 0, "rolled": 0, "still": 0, "through": [], "turns": turns,
		"start": [hz, next, start.x, start.z, speed, rad_to_deg(angle), fall],
		"held": rad_to_deg(way.signed_angle_to(held, Vector3.UP)) if held != Vector3.ZERO else null}


func _make_plan() -> void:
	var places = terrain.map().landing_places()
	var goal := Vector3(terrain.map().landmark.x, 0.0, terrain.map().landmark.z)
	var on := {}
	for i in places.at.size():
		on.get_or_add(places.deck[i], []).append(i)
	if grid:
		var from: Vector3 = places.at[on[places.deck_before][0]]
		var area: Rect2 = terrain.map().play_rect.grow(GRID_BEYOND_M)
		for z in range(int(area.position.y), int(area.end.y), int(GRID_M)):
			for x in range(int(area.position.x), int(area.end.x), int(GRID_M)):
				var at := Vector3(x, 0.0, z)
				_plan_fall(from, at, _flat_way(at, goal), TOWARD_SPEEDS[0])
				_plan_fall(from, at, _flat_way(at, goal), TOWARD_SPEEDS[-1])
		return
	if toward and LEAPT.has(park.DEFS[0]["map"]):
		var leap: Array = LEAPT[park.DEFS[0]["map"]]
		var here: Vector3 = places.at[on[places.deck_before][0]]
		for i: int in on[places.deck_before]:
			here = places.at[i] if places.at[i].distance_to(leap[0]) < here.distance_to(leap[0]) else here
		_plan_fall(_rim(here, _flat_way(here, leap[0])), leap[0], _flat_way(here, leap[0]), leap[1])
	for deck: int in on:
		for k in WAY_PLACES:
			var i: int = on[deck][(2 * k + 1) * on[deck].size() / (2 * WAY_PLACES)]
			var here: Vector3 = places.at[i]
			var to_goal := _flat_way(here, goal)
			var headings := [to_goal, _flat_way(here, Vector3(places.onward[i].x, 0.0, places.onward[i].y))]
			if deck == goal_deck:
				headings = range(8).map(func(part: int) -> Vector3: return Vector3.BACK.rotated(Vector3.UP, TAU * part / 8.0))
			if ways:
				for way: Vector3 in headings:
					for speed: float in WAY_SPEEDS:
						var rim := _rim(here, way)
						plan.append([rim, _over(rim, way), way, speed, 0.0])
			elif deck != goal_deck:
				var rim := _rim(here, to_goal)
				for m in range(int(TOWARD_EVERY_M), int(Vector2(goal.x - rim.x, goal.z - rim.z).length()), int(TOWARD_EVERY_M)):
					for speed: float in TOWARD_SPEEDS:
						_plan_fall(rim, rim + to_goal * m, to_goal, speed)


func _plan_fall(from: Vector3, at: Vector3, way: Vector3, speed: float) -> void:
	var net_y: float = terrain.map().sky_below()
	if terrain.height(at.x, at.z) < net_y - Tuning.RADIUS:
		plan.append([from, Vector3(at.x, net_y - 0.1, at.z), way, speed, TOWARD_FALL])


func _flat_way(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()


# The net sees the ball roll on every deck, and then catches it so often.
func _fell_before(net, over_the_net: Vector3) -> void:
	var places = terrain.map().landing_places()
	var seen := {}
	for i in places.at.size():
		if not seen.has(places.deck[i]):
			seen[places.deck[i]] = true
			net.step(1.0 / hz, places.at[i] + Vector3.UP * Tuning.RADIUS, Vector3.ZERO, Vector3.BACK)
	for i in falls:
		net.step(1.0 / hz, Vector3(over_the_net.x, terrain.map().sky_below() - 1.0, over_the_net.z), Vector3.DOWN, Vector3.BACK)
		net.reset()


func _find_grounds() -> void:
	for node in ParkGraph.SIDE * ParkGraph.SIDE:
		if graph.flags(node) & ParkGraph.OPEN != 0 and graph.position(node).y > terrain.map().sky_below():
			var deck: int = terrain.map().landing_places().deck_at(graph.position(node))
			grounds.get_or_add(deck, []).append(graph.position(node))


# The point where a ball that leaves a deck on this way is just in the air.
func _over(rim: Vector3, way: Vector3) -> Vector3:
	return rim + Vector3.UP * Tuning.RADIUS * 1.5 + way * EDGE_STEP_M


# The last point of a deck that a ball crosses on this way.
func _rim(from: Vector3, way: Vector3) -> Vector3:
	var at := from
	for i in int(EDGE_LOOK_M / EDGE_STEP_M):
		var next_at := at + way * EDGE_STEP_M
		var ground: float = terrain.height(next_at.x, next_at.z)
		if ground < terrain.map().sky_below():
			break
		at = Vector3(next_at.x, ground, next_at.z)
	return at


func _find_drawn() -> void:
	for pattern: String in ["hd_weaver_house_?", "hd_walk_*"]:
		for piece: Node in terrain.geometry_root(1).find_children(pattern, "Node3D", true, false):
			if "_LOD" in piece.name or not piece.find_children("*Col*", "StaticBody3D", true, false).is_empty():
				continue
			for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false) + ([piece] if piece is MeshInstance3D else []):
				drawn.append([String(piece.name), view.mesh.generate_triangle_mesh(), view.global_transform.affine_inverse()])


# Tells once for each ball and piece that the ball's middle went through it.
func _watch_drawn(trial: Dictionary, p: Vector3) -> void:
	var before: Vector3 = trial.get("before", p)
	trial.before = p
	for row in drawn:
		if row[0] in trial.through or row[1] == null:
			continue
		if not row[1].intersect_segment(row[2] * before, row[2] * p).is_empty():
			trial.through.append(row[0])
			print("THROUGH ", JSON.stringify([trial.start[1], row[0], p.x, p.y, p.z]))


# A gutter under each long side of the first deck, deep enough to hold any ball that rolls over.
func _set_trap() -> void:
	var spawn: Vector3 = terrain.spawn_point(1)
	for side: float in [-1.0, 1.0]:
		var rim := _rim(spawn + Vector3.BACK * SIDE_ALONG_M.y * 0.5, Vector3.RIGHT * side)
		for part: Array in [[Vector3(10.0, -9.0, 0.0), Vector3(24.0, 1.0, 160.0)], [Vector3(21.0, 0.0, 0.0), Vector3(1.0, 30.0, 160.0)]]:
			var body := StaticBody3D.new()
			body.name = "TrapCol"
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = part[1]
			body.add_child(shape)
			body.position = rim + part[0] * Vector3(side, 1.0, 1.0)
			terrain.geometry_root(1).add_child(body, true)


# On a deck, and no edge near.
func _well_on(p: Vector3) -> bool:
	for k in 8:
		var near := p + Vector3.BACK.rotated(Vector3.UP, TAU * k / 8.0) * BACK_ON_M
		if terrain.height(near.x, near.z) < terrain.map().sky_below():
			return false
	return true


# Whether the landmark can be reached from the ground here.
func _leads_on(p: Vector3) -> bool:
	for n: int in graph.disc_nodes(Vector2(p.x, p.z), 8.0):
		if graph.flags(n) & ParkGraph.OPEN != 0 and is_finite(graph.d_land[n]) and graph.position(n).y >= terrain.map().sky_below():
			return true
	return false


# With --slow: the deck it left, the deck it came down on, how many decks further on that is, and whether it went back.
func _decks(from: Vector3, to: Vector3) -> Array:
	var places = terrain.map().landing_places()
	var a: int = places.deck_at(from)
	var b: int = places.deck_at(to)
	return [a, b, places.step[b] - places.step[a], places.is_back(a, b)]


# How far a ball has come from here toward the landmark's deck, as a share of the gap, and how straight its way is.
func _over_the_gap(from: Vector3, at: Vector3, way: Vector3) -> Array:
	var places = terrain.map().landing_places()
	var gap := Vector3.INF
	for i in places.at.size():
		if places.deck[i] == goal_deck and Vector3(places.at[i].x - from.x, 0.0, places.at[i].z - from.z).length() < gap.length():
			gap = Vector3(places.at[i].x - from.x, 0.0, places.at[i].z - from.z)
	return [(at - from).dot(gap) / gap.length_squared(), way.dot(gap.normalized())]


func _done(trial: Dictionary) -> bool:
	var player: PlayerBall = trial.player
	var p := player.shown_position()
	var v: Vector3 = player.state.velocity
	var net: CatchNet = trial.net
	var result := ""
	if trial.has("down"):
		trial.after += 1
		if trial.after >= hz:
			print("DROP ", JSON.stringify(trial.down + [player.state.planar_speed()] + trial.decks))
			return true
	elif not terrain.contains(p):
		result = "outside"
	elif p.y <= terrain.floor_height(p.x, p.z) - Flow.RESCUE_DEPTH:
		result = "buried"
	elif player.state.on_floor() and terrain.height(p.x, p.z) > terrain.map().sky_below() and (trial.throws > 0 or not (rims or slow or cases)):
		result = "deck"
	elif trial.still >= hz * STILL_S:
		result = "stuck"
	elif trial.rolled >= hz and (not sides or _well_on(p)):
		# It never needed the net: a jump that came down on the deck again.
		result = "deck"
	elif trial.ticks >= hz * LIMIT_S:
		result = "timeout"
	if result != "":
		# Hz, sample, start x/z, planar speed, heading degrees, fall speed, outcome,
		# throws, seconds since it last stood on a deck, final planar speed, final x/y/z, net state, final velocity x/z,
		# degrees from the first way to the held stick (null without one), whether the deck leads on, planar speed a
		# second after the ball came down. The speed at the touch itself can be read before or after the impact.
		var line: Array = trial.start + [result, trial.throws, float(trial.ticks - trial.left) / hz,
			player.state.planar_speed(), p.x, p.y, p.z, net.state, v.x, v.z, trial.held, _leads_on(p)]
		if result != "deck":
			print("DROP ", JSON.stringify(line + [player.state.planar_speed()]))
			return true
		trial.down = line
		trial.after = 0
		trial.decks = _decks(trial.off, p) + trial.get("gap", []) if trial.off.is_finite() else []
		if lip and trial.has("arc"):
			print("ARC ", JSON.stringify([trial.start[1], trial.start[4], trial.arc[1], float(trial.ticks - trial.arc[2]) / hz, Vector2(p.x - trial.arc[0].x, p.z - trial.arc[0].z).length(), p.x, p.z]))
	var before := Time.get_ticks_usec()
	var push := net.step(1.0 / hz, p, v, trial.way, unled, fight)
	var elapsed := Time.get_ticks_usec() - before
	if only and net.state != trial.get("state", ""):
		trial.state = net.state
		print("TELL %d %.2fs %s at %.0f/%.0f/%.0f going %.0f/%.0f/%.0f" % [trial.start[1], float(trial.ticks) / hz, net.state, p.x, p.y, p.z, v.x, v.y, v.z])
	if not net.facts.is_empty():
		costs.append(elapsed)
	if CatchNet.CATCH in net.facts and not trial.has("gap") and plan:
		trial.gap = _over_the_gap(trial.off, p, trial.way)
	if CatchNet.THROW in net.facts:
		trial.throws += 1
		trial.arc = [p, p.y, trial.ticks]
		player.refresh_air()
	if push != Vector3.ZERO:
		player.add_external_accel(push)
	if trial.has("arc"):
		trial.arc[1] = maxf(trial.arc[1], p.y)
	trial.ticks += 1
	if sides:
		_watch_drawn(trial, p)
	trial.still = trial.still + 1 if sides and v.length() < STILL_MPS else 0
	if trial.throws == 0 and player.state.on_floor() and terrain.height(p.x, p.z) > terrain.map().sky_below():
		trial.left = trial.ticks
	trial.rolled = trial.rolled + 1 if player.state.on_floor() and terrain.height(p.x, p.z) > terrain.map().sky_below() else 0
	if trial.turns != null and trial.ticks % (hz * TURNS_S) == 0:
		player.drive_basis = Basis(Vector3.UP, trial.turns.randf_range(0.0, TAU))
	return false
