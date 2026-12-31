extends RefCounted

@warning_ignore_start("return_value_discarded")

# Where the machine stands that wears the part the last run left (build/last_part.gd): the good ground nearest to the place
# where the ball broke, far enough from the arrival, the Warden, the racks and any other guard that its fight stays its own.

const Activities := preload("res://src/world/activities.gd")
const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const GuardRows := preload("res://src/world/guard_rows.gd")
const LastPart := preload("res://src/build/last_part.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Progress := preload("res://src/core/progress.gd")
const RunState := preload("res://src/core/run_state.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")

const ID := "left_part"
const HEALTH := 1.5
# Each is more than the 54 m its fight reaches from the post.
const FROM_ARRIVAL_M := 110.0
const FROM_WARDEN_M := 120.0
const FROM_RACK_M := 72.0
const FROM_GUARD_M := 110.0
const FEET_M := 8.1
const LEVEL_M := 1.4


# A test may set the world up on less than a whole context: then nothing is left behind.
static func listen(with: RefCounted) -> void:
	var ctx := with as Context
	if ctx == null:
		return
	var events: GameEvents = ctx.events
	events.player_died.connect(leave.bind(ctx))


# The ball broke here, or in this park's bowl, which is no place in the park.
static func leave(ctx: Context) -> void:
	var flow: Flow = ctx.flow
	var run: RunState = ctx.run
	var player: Player = ctx.player
	LastPart.leave(ctx.profile, run.parts, str(ParkDefs.of(run.stage)["map"]), Vector3.INF if flow.in_arena else player.shown_position())
	_keep(ctx)


# The row for part_guard.gd in this park, or an empty one.
static func row_in(ctx: Context, map: ParkMap) -> Dictionary:
	var run: RunState = ctx.run
	var left := LastPart.left(ctx.profile)
	if left.is_empty() or str(map.park.get("map", "")) != left["map"] or not LastPart.fits(str(left["part"]), run.class_id()):
		return {}
	var at: Vector2 = left["at"]
	var spot := place(map, at if at.is_finite() else map.beacon)
	if not spot.is_finite():
		return {}
	var heavy: String = PackMuster.KIN[ParkDefs.world_of(run.stage)]["heavy"]
	return {"id": ID, "enemy": heavy, "at": [spot.x, spot.y], "wears": left["part"], "health": HEALTH, "yours": true}


# Once the ball has the part, it lies nowhere any more.
static func watch(ctx: Context, post: PartGuard) -> void:
	post.taken.connect(func() -> void:
		LastPart.take_back(ctx.profile)
		_keep(ctx))


static func _keep(ctx: Context) -> void:
	var progress: Progress = ctx.progress
	if progress != null:
		progress.keep_profile()


# Not finite where the park has no such ground. `taken` are posts that stand there besides those of guard_rows.gd.
static func place(map: ParkMap, fell: Vector2, taken: Array[Vector2] = []) -> Vector2:
	var park := str(map.park["map"])
	var graph: ParkGraph = Activities.shared_graph("res://assets/park/%s/graph.bin" % park)
	if graph == null:
		return Vector2.INF
	var away: Array[Vector3] = [Vector3(map.spawn.x, map.spawn.y, FROM_ARRIVAL_M), Vector3(map.beacon.x, map.beacon.y, FROM_WARDEN_M)]
	for rack: Dictionary in map.ring_spots:
		var hangs: Vector2 = rack["at"]
		away.append(Vector3(hangs.x, hangs.y, FROM_RACK_M))
	for row: Dictionary in GuardRows.of(park):
		away.append(Vector3(row["at"][0], row["at"][1], FROM_GUARD_M))
	for post: Vector2 in taken:
		away.append(Vector3(post.x, post.y, FROM_GUARD_M))
	var best := Vector2.INF
	var nearest := INF
	for node: int in graph.node_count():
		var at := Vector2(graph.px[node], graph.pz[node])
		var gap := at.distance_squared_to(fell)
		if gap < nearest and away.all(func(it: Vector3) -> bool: return at.distance_to(Vector2(it.x, it.y)) >= it.z) \
				and is_finite(graph.d_spawn_node(node)) and SafeGround.good(graph, map.play_rect, node) and _level(graph, node, at):
			nearest = gap
			best = at
	return best


static func _level(graph: ParkGraph, node: int, at: Vector2) -> bool:
	for near: int in graph.disc_nodes(at, FEET_M):
		if absf(graph.py[near] - graph.py[node]) > LEVEL_M:
			return false
	return true
