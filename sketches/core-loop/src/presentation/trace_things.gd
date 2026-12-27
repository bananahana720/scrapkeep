extends Node

# The things beside a ground trace (THINGS in ground_traces.gd) fly off when the ball touches them, like the park's own
# small props (prop_kicks.gd). They have no body, so they never slow the ball. On a retry they stand again.

const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const Tuning := preload("res://src/movement/tuning.gd")

signal prop_kicked(at: Vector3, mode: String, speed: float, stuff: String)

var _ctx
var _kicks := PropKicks.new()
var _things: Array[Node3D] = []


func setup(ctx) -> void:
	name = "TraceThings"
	_ctx = ctx
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): _kicks.clear())


func _process(delta: float) -> void:
	var terrain = _ctx.terrain
	if _ctx.player == null or _ctx.player.frozen() or not terrain.is_ready(terrain.stage):
		return
	if not _kicks.indexed:
		var traces: Node = terrain.geometry_root(terrain.stage).get_node_or_null("GroundTraces")
		if traces != null and traces.has_node("Steps"):
			return
		stand(traces.get_children().filter(func(child: Node) -> bool: return child.has_meta("high_m")) if traces != null else [])
	if not _things.is_empty() and is_instance_valid(_things[0]):
		roll(delta, _ctx.player.shown_position(), _ctx.player.state.velocity, terrain.ground_callable(terrain.stage))


# Puts every thing back where it stood at first.
func stand(things: Array) -> void:
	_things.assign(things)
	# PropKicks moves places in a batch. This one is never drawn: the things take their places from it.
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# Without a mesh, even an empty one, the renderer reports an error in every picture in which a thing moves.
	batch.multimesh.mesh = ArrayMesh.new()
	batch.multimesh.instance_count = things.size()
	var places := []
	for thing: Node3D in _things:
		thing.transform = thing.get_meta("home")
		places.append({"pos": thing.position, "basis": thing.basis, "scale": 1.0, "height": thing.get_meta("high_m"), "kind": String(thing.name)})
	batch.set_meta("dress_members", places)
	_kicks.index(places, func(_place: Dictionary) -> bool: return true, [batch])
	batch.free()


# The unseen batch that holds the places.
func unseen_batch() -> MultiMesh:
	return _kicks.copies_of(0)[0][0]


func roll(delta: float, ball_at: Vector3, velocity: Vector3, ground: Callable) -> void:
	var height := func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y
	for kick: Dictionary in _kicks.step(delta, ball_at, velocity, Tuning.RADIUS, height):
		prop_kicked.emit(kick["at"], kick["mode"], kick["speed"], kick["stuff"])
	for k in _things.size():
		_things[k].transform = _kicks.current_of(k)
