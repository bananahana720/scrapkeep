extends RefCounted

@warning_ignore_start("return_value_discarded")

# The way out of a mark on the ground that was open when it hit: over the ground from the ball to the nearest place that
# no mark covered, with nothing solid and no drop in between. A way ahead of the rolling ball is worth more than one
# behind it, and one it had no time to roll counts as shut.
# way_out.gd leads the ball out of one mark while it still can. This looks back once, after the blow, at every mark there was.

const Context := preload("res://src/core/context.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Player := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const TURNS := 32
const STEP_M := 0.5
# The ball's own width and a little more is clear of the mark at the end.
const CLEAR_M := 1.4
const FARTHEST_M := 16.0
# Slower than this nobody has to stay, for the slowest ball picks up speed.
const LEAST_MPS := 8.0
const BLINK_S := 0.35
const UNTIMED_S := 1.0
const AHEAD := 0.45
const UP_M := 1.0


# Tells `seen` the way and the frame of the blow that took the last health. The marks are gone a moment later, so it is
# looked for while the blow lands.
static func listen(ctx: Context, seen: Callable) -> void:
	var events: GameEvents = ctx.events
	events.player_blow.connect(look_back.bind(ctx, seen))


static func look_back(blow: Dictionary, ctx: Context, seen: Callable) -> void:
	var run: RunState = ctx.run
	if not run.took_last_health():
		return
	var player: Player = ctx.player
	var terrain: Terrain = ctx.terrain
	# Not every place that hurts the ball has a full fight in it, and without one nobody knows what the ball can roll to.
	var rolls := Callable(ctx.spawner, &"ball_can_roll")
	if not rolls.is_valid():
		return
	seen.call(find(marks(player.get_tree()), terrain, player.ball_position(), player.state.velocity, rolls), int(blow["frame"]))


# The marks on the ground that hit just now. A mark may be on its way out of the tree when its blow is told.
static func marks(tree: SceneTree) -> Array[Telegraph]:
	var out: Array[Telegraph] = []
	for node: Node in tree.get_nodes_in_group(Threat.GROUP):
		var mark := node as Telegraph
		# A wave is jumped and what hangs in the air is ducked: neither is left over the ground.
		if mark != null and mark.type != Threat.Type.WAVE and not mark.aerial and mark.is_hostile():
			out.append(mark)
	return out


# `rolls` says whether the ball can roll from one place to another.
# Points along the way, from the ball to where it was safe. Empty when no mark covered the ball or no way was open.
static func find(all: Array[Telegraph], terrain: Terrain, ball: Vector3, velocity: Vector3, rolls: Callable) -> PackedVector3Array:
	var hit: Array[Telegraph] = []
	hit.assign(all.filter(func(mark: Telegraph) -> bool: return mark.progress >= 1.0 and mark.contains(ball)))
	if hit.is_empty():
		return []
	var warned := 0.0
	for mark: Telegraph in hit:
		warned = maxf(warned, mark.warn_seconds if mark.warn_seconds > 0.0 else UNTIMED_S)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var reach := minf(FARTHEST_M, maxf(flat.length(), LEAST_MPS) * maxf(0.0, warned - BLINK_S))
	var best := PackedVector3Array()
	var least := INF
	for turn: int in TURNS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * turn / TURNS)
		var path := _walk(all, terrain, ball, way, reach, rolls)
		if path.is_empty():
			continue
		var cost := (path.size() - 1) * STEP_M * (1.0 - AHEAD * way.dot(flat.normalized()))
		if cost < least:
			least = cost
			best = path
	return best


static func _walk(all: Array[Telegraph], terrain: Terrain, ball: Vector3, way: Vector3, reach: float, rolls: Callable) -> PackedVector3Array:
	var path := PackedVector3Array([_on_ground(terrain, ball)])
	var clear := 0.0
	for step: int in range(1, ceili((reach + CLEAR_M) / STEP_M) + 1):
		var at := _on_ground(terrain, ball + way * step * STEP_M)
		var covered := all.any(func(mark: Telegraph) -> bool: return mark.contains(at + Vector3.UP * UP_M))
		path.append(at)
		clear = 0.0 if covered else clear + STEP_M
		if clear >= CLEAR_M:
			return path if rolls.call(path[0], at) else PackedVector3Array()
	return []


static func _on_ground(terrain: Terrain, at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.ground_below(at), at.z)
