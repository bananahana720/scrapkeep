extends Node3D

# Stands Brindle at his job in the park that has a row for him and lets him notice the ball.
# Everything here is only to look at. Nothing touches, holds or steers the ball.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Jobs := preload("res://src/core/brindle_jobs.gd")
const BallSense := preload("res://src/combat/ball_sense.gd")
const Figure := preload("res://src/presentation/brindle_figure.gd")

const VIEW_END_M := 220.0
const DESK_SIZE := Vector3(1.5, 0.05, 0.54)
const DESK_TOP := 0.70
const DESK_AHEAD := 0.62
const WOOD := Color("7a6248")

var ctx
var figure: Figure
var mind: Jobs.Mind
var _row := {}
var _stage := -1
var _wanted: Array[String] = []
var _hooked := true


func setup(context) -> void:
	ctx = context
	name = "BrindleAtWork"
	ctx.events.stage_entered.connect(func(stage: int, _retry: bool): _enter(stage))
	ctx.events.stage_content_cleared.connect(func(_reason: String): _leave())
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_enter(ctx.terrain.stage)


# Whether the player hooked him out of his wreck. Decides coat, moves and ticket.
func set_hooked(hooked: bool) -> void:
	_hooked = hooked
	if figure != null:
		_take_up_work()


func _enter(stage: int) -> void:
	_leave()
	_stage = stage
	_row = Jobs.row(String(ctx.stages.of(stage).map))
	if _row.is_empty() or AppShell.headless():
		return
	for path in Figure.files():
		if ResourceLoader.exists(path):
			BackgroundLoads.request(path)
			_wanted.append(path)


func _leave() -> void:
	for path in _wanted:
		BackgroundLoads.drop(path)
	_wanted.clear()
	for child in get_children():
		child.queue_free()
	figure = null
	mind = null
	_row = {}


func _exit_tree() -> void:
	_leave()


func _process(delta: float) -> void:
	if not _wanted.is_empty():
		_poll()
	if mind == null:
		return
	visible = ctx.flow.in_play()
	var place := figure.global_position
	var at: Vector3 = ctx.player.shown_position()
	var near := BallSense.sense(at, ctx.player.planar_velocity(), 0.0, place, 0.0, Jobs.SEES_S)
	var metres := Vector2(at.x - place.x, at.z - place.z).length()
	var move := mind.step(delta, near.seconds, near.gap, metres)
	if move != "":
		figure.play(move)
	figure.gaze.target = at
	figure.gaze.attention = mind.attention()


func _poll() -> void:
	for path in _wanted:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var got := {}
	for path in _wanted:
		got[path] = BackgroundLoads.take(path)
	_wanted.clear()
	if got.size() < Figure.files().size() or got.values().has(null):
		push_warning("brindle_at_work: his model or a texture is missing")
		return
	_stand(got)


func _stand(got: Dictionary) -> void:
	var ground: Callable = ctx.terrain.ground_callable(_stage)
	var at: Vector2 = _row.at
	var ahead: Vector2 = (_row.looks_at - at).normalized()
	figure = Figure.new()
	add_child(figure)
	figure.global_position = ground.call(at.x, at.y, 0.0)
	figure.rotation.y = atan2(-ahead.x, -ahead.y)
	var art := {}
	for kind in Figure.ART_KINDS:
		art[kind] = got[Figure.ART % kind]
	figure.build(got[Figure.MODEL], art)
	figure.add_child(_plain_desk())
	for view: GeometryInstance3D in figure.find_children("*", "GeometryInstance3D", true, false):
		view.visibility_range_end = VIEW_END_M
	_take_up_work()


func _take_up_work() -> void:
	figure.wear(_hooked)
	mind = Jobs.Mind.new(Jobs.JOBS[_row.job]["hooked" if _hooked else "singed"], figure.lengths())
	figure.play(mind.moves.work)


# Stands in until the real desk is there: a board on four legs and a stool, at the heights his paws expect.
func _plain_desk() -> Node3D:
	var desk := Node3D.new()
	desk.name = "PlainDesk"
	desk.position = Vector3(0.0, 0.0, -DESK_AHEAD)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = WOOD
	wood.roughness = 0.9
	var boxes := [[DESK_SIZE, Vector3(0.0, DESK_TOP - 0.025, 0.0)], [Vector3(0.38, 0.05, 0.38), Vector3(0.0, 0.335, 0.74)], [Vector3(0.10, 0.31, 0.10), Vector3(0.0, 0.155, 0.74)]]
	for x in [-0.68, 0.68]:
		for z in [-0.21, 0.21]:
			boxes.append([Vector3(0.06, DESK_TOP - 0.05, 0.06), Vector3(x, (DESK_TOP - 0.05) * 0.5, z)])
	for box in boxes:
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box[0]
		view.mesh = mesh
		view.position = box[1]
		view.material_override = wood
		view.set_meta("no_ink", true)
		desk.add_child(view)
	return desk
